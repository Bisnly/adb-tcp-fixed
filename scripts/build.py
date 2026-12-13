#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""adb_tcp_fixed 打包 + 自检（本地与 CI 共用同一脚本）。

做三件事：
1) 按 Magisk 模块规范写 zip：脚本与 update-binary 权限 0755，其余 0644，时间戳固定；
2) 解压回来逐文件 sha256 比对，并校验 CRC；
3) 打印清单、sha256 与体积。

模块文件是**显式清单**（MODULE_FILES + 两个目录），不扫仓库根，
避免把 scripts/、.github/、README 这些非模块内容打进安装包。

用法：
    python scripts/build.py            # 输出到 dist/adb_tcp_fixed-<version>.zip
    python scripts/build.py --out X.zip
"""
from __future__ import annotations

import argparse
import hashlib
import os
import shutil
import sys
import tempfile
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
DATE = (1980, 1, 1, 0, 0, 0)

# 模块根文件（顺序即打包顺序）
MODULE_FILES = [
    "module.prop",
    "ctl.sh",
    "action.sh",
    "service.sh",
    "watch.sh",
    "uninstall.sh",
    "README.txt",   # 模块包内自带的速查说明（与本机版文件集保持一致）
]
# 模块目录
MODULE_DIRS = [
    "webroot",
    "META-INF/com/google/android",
]


def version() -> str:
    for line in open(os.path.join(REPO, "module.prop"), encoding="utf-8"):
        if line.startswith("version="):
            return line.split("=", 1)[1].strip()
    return "unknown"


def need_exec(rel: str) -> bool:
    return rel.endswith(".sh") or rel.endswith("update-binary")


def sha(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()


def collect() -> list[str]:
    files: list[str] = []
    for rel in MODULE_FILES:
        if not os.path.isfile(os.path.join(REPO, rel)):
            sys.exit(f"[x] 缺少模块文件: {rel}")
        files.append(rel)
    for d in MODULE_DIRS:
        base = os.path.join(REPO, d)
        if not os.path.isdir(base):
            sys.exit(f"[x] 缺少模块目录: {d}")
        for root, _, names in os.walk(base):
            for n in sorted(names):
                full = os.path.join(root, n)
                files.append(os.path.relpath(full, REPO).replace(os.sep, "/"))
    return sorted(set(files))


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="")
    args = ap.parse_args()

    out = args.out or os.path.join(REPO, "dist", f"adb_tcp_fixed-{version()}.zip")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    if os.path.exists(out):
        os.remove(out)

    files = collect()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as zf:
        for rel in files:
            data = open(os.path.join(REPO, rel), "rb").read()
            # 保险：文本一律归一化成 LF。Windows 上克隆仓库可能被换成 CRLF，
            # 而 CRLF 的 shell 脚本在 Android 上会直接执行失败。
            if b"\r\n" in data:
                data = data.replace(b"\r\n", b"\n")
            zi = zipfile.ZipInfo(rel, date_time=DATE)
            # create_system 固定为 3(Unix)：Windows 上默认是 0，
            # 会让同一份源码在 Windows / Linux 上打出**不同 sha256** 的 zip，
            # 用户就无法用「本地重建的哈希」核对官方 Release。固定后跨平台可复现。
            zi.create_system = 3
            zi.external_attr = (0o755 if need_exec(rel) else 0o644) << 16
            zi.compress_type = zipfile.ZIP_DEFLATED
            zf.writestr(zi, data)

    print("=" * 60)
    print("产物:", os.path.relpath(out, REPO))
    print("版本:", version())
    print("大小: %d 字节" % os.path.getsize(out))
    print("sha256:", sha(open(out, "rb").read()))
    print("=" * 60)

    bad = 0
    with zipfile.ZipFile(out) as zf:
        if zf.testzip() is not None:
            print("[x] ZIP CRC 损坏:", zf.testzip())
            return 1
        print("%-46s %-6s %s" % ("文件", "权限", "sha256(前12)"))
        for rel in files:
            zi = zf.getinfo(rel)
            mode = (zi.external_attr >> 16) & 0o777
            data = zf.read(rel)
            want = open(os.path.join(REPO, rel), "rb").read().replace(b"\r\n", b"\n")
            ok = sha(data) == sha(want)
            if not ok:
                bad += 1
            print("%-46s %-6o %s %s" % (rel, mode, sha(data)[:12], "" if ok else "  <-- 不一致"))
        # 权限校验：可执行脚本必须是 0755
        for rel in files:
            if need_exec(rel):
                mode = (zf.getinfo(rel).external_attr >> 16) & 0o777
                if mode != 0o755:
                    print("[x] 可执行位缺失:", rel, oct(mode))
                    bad += 1

    # 模拟安装后的布局
    tmp = tempfile.mkdtemp(prefix="adbmod_")
    try:
        with zipfile.ZipFile(out) as zf:
            zf.extractall(tmp)
        page = os.path.join(tmp, "webroot", "index.html")
        assert os.path.isfile(page), "webroot 未落盘"
        assert os.path.getsize(page) > 3000, "webroot 内容异常"
        print("\n模拟安装: webroot/index.html %d 字节  OK" % os.path.getsize(page))
    finally:
        shutil.rmtree(tmp, ignore_errors=True)

    if bad:
        print("\n失败：%d 项自检不通过" % bad)
        return 1
    print("\n全部 %d 个文件自检通过" % len(files))
    return 0


if __name__ == "__main__":
    sys.exit(main())
