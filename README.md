# adb_tcp_fixed · 无线调试热开关（固定端口 53857）

一个 Magisk 模块：**把手机变成「随时可连的无线 adb 设备」**，并且**点一下就能开/关，不用重启**。

- 默认 TCP 端口 **53857**（随机选取，避开常见占用位；可用环境变量 `ADB_TCP_PORT` 覆盖）
- 三种用法：KsuWebUI 图形界面点一下 / Magisk 模块页「执行」按钮 / 模块开关自动联动
- 模块开关与「开发者选项 → USB 调试」**双向同步**，你动哪边另一边都跟着变
- 开机自动对齐一次，重启手机后不用再手动开

> 适用：Android 11+ / Magisk、KernelSU、APatch（Zygisk 注入无关，纯 shell 实现）。
> 适用 Android 11+；已验证环境：Android 12 / 13 + Magisk、KernelSU、APatch。

---

## 一、它解决什么问题

用 `adb connect <手机IP>:53857` 连手机调试时，最烦的是三件事：

1. **每次都要先去开发者选项里打开「USB 调试」**，再回电脑敲 `adb tcpip 5555`；
2. **手机重启后 Wi-Fi IP 变了**，旧命令直接失效，得重新查 IP；
3. 想**彻底关掉**无线调试时，`adb kill-server` 杀不掉监听端口，端口还开着等于留了后门。

本模块把这三件事变成一个开关：**开 = 调试口在 53857 上热启动；关 = 端口与开关一起收干净**。

---

## 二、安装

1. 从 [Releases](https://github.com/Bisnly/adb-tcp-fixed/releases) 下载 `adb_tcp_fixed-<版本>.zip`；
2. Magisk / KernelSU → 模块 → **从本地安装**，选这个 zip；
3. 重启（首次安装需要重启一次，之后都免重启）。

> 也可以在 Magisk 管理器里点「模块 → 检查更新」，模块已内置 `updateJson`，会直接指向本仓库的 Releases。

---

## 三、三种用法（任选，互不冲突）

### 1）图形界面（推荐）

装 [KsuWebUI Standalone](https://github.com/a13e300/KsuWebUI)（包名 `io.github.a13e300.ksuwebui`），
在它的模块列表里找到本模块 → 状态卡片 → 点「开启无线调试 / 关闭」。

页面直接给出**当前手机 IP + 端口**和现成的 `adb connect` 命令，可一键复制。
手机换 Wi-Fi 后 IP 会变，页面每次打开都会重新读取当前 IP。

> WebUI 通过 `libsu` 以 root 读取本模块的 `webroot/`，并向页面注入 `window.ksu`：
> `ksu.exec(cmd, cb)` → `cb(code, stdout, stderr)`、`ksu.toast(msg)`、`ksu.moduleInfo()`。
> 首次打开会弹一次 root 授权，允许即可。KsuWebUI 是独立实现，官方声明兼容 Magisk / KernelSU / APatch。

### 2）Magisk 模块页「执行」按钮

Magisk 28.0+（APatch / KernelSU 也有）。点一下 = 立即开/关（热切换）。

### 3）模块开关自动联动（v3 起）

- **启用模块** → 5 秒内自动打开 USB 调试 + 无线端口 53857；
- **禁用模块** → 5 秒内自动关闭。

靠 `/data/adb/service.d/adb_tcp_fixed_watch.sh` 实现。它装在**模块目录之外**，所以模块被禁用时它照样运行。
不想自动联动：删掉 `/data/adb/service.d/adb_tcp_fixed_watch.sh` 后重启，WebUI 与「执行」按钮仍然可用。

---

## 四、手动排查

```sh
sh /data/adb/modules/adb_tcp_fixed/ctl.sh status   # 看真实状态
sh /data/adb/modules/adb_tcp_fixed/ctl.sh on       # 手动开
sh /data/adb/modules/adb_tcp_fixed/ctl.sh off      # 手动关
sh /data/adb/modules/adb_tcp_fixed/ctl.sh toggle   # 切换

cat /data/local/tmp/adb_tcp_fixed.log              # 操作日志
cat /data/adb/adb_tcp_fixed_watch.pid              # 守护进程 pid
```

`ctl.sh status` 输出是 `KEY=VALUE`，便于脚本解析：

```
ADB=1  TCP=53857  PERSIST=53857  ADBD=running  MOD=on  IP=192.0.2.23  PORT=53857  STATE=on
```

电脑上：

```sh
adb connect 192.0.2.23:53857
```

---

## 五、实现要点（踩过的坑）

| 坑 | 现象 | 本模块的做法 |
|---|---|---|
| **root shell 写不了 `ctl.*`** | `setprop ctl.start adbd` 无报错也没效果；端口写了、开关也开了，adbd 压根没重启，TCP 不监听 | 用 framework 开关制造一次真正的 stop→start：`adb_enabled 0` → 写端口 → `adb_enabled 1`，由 system_server（有 init 权限）按新端口拉起 adbd |
| **关闭时用 `ctl.restart adbd`** | 关不掉，`restart` 会把 adbd 又拉起来 | 关闭路径**绝不用 restart**，只靠 `adb_enabled 0`；仅在 framework 没停住时兜底 `ctl.stop` |
| **Magisk 启用/禁用模块不执行任何动作** | 官方语义就是「重启后生效」，拨开关不反映到开发者选项 | 在 `/data/adb/service.d/` 放一个常驻守护脚本轮询模块目录的 `disable` 标记；**边沿触发**（只在状态变化时动作），所以你手动在开发者选项关掉调试，它不会 5 秒后又给你打开 |
| **部分国产 ROM 开机回写调试开关** | 开机后被系统改回去 | 开机后 120 秒内持续对齐 |
| **手机换 Wi-Fi 后 IP 变** | 旧的 `adb connect` 命令失效 | WebUI 每次打开重新读 `wlan0` 当前 IP |

---

## 六、文件说明

| 文件 | 作用 |
|---|---|
| `module.prop` | 模块信息；`description` 会被脚本写入当前状态 |
| `ctl.sh` | 真正的控制逻辑：`status / on / off / toggle`，输出 `KEY=VALUE` |
| `action.sh` | Magisk「执行」按钮入口；顺便把意外退出的守护进程拉回来 |
| `service.sh` | 开机兜底（仅当守护脚本缺失时动作一次） |
| `watch.sh` | 模块开关 ↔ 调试开关的联动守护，装到 `/data/adb/service.d/` |
| `webroot/index.html` | WebUI 界面（单文件，无外部依赖） |
| `uninstall.sh` | 卸载清理：停守护、删脚本、清端口、按用户原状态决定是否重启 adbd |
| `scripts/build.py` | 打包 + 自检（本地与 CI 同一脚本） |
| `scripts/sim/` | **仿真回归台**：mock 掉 `settings/getprop/setprop/ip`，在电脑上验证 `ctl.sh` 逻辑，不碰真机 |

---

## 七、开发与构建

```sh
# 打包 + 自检（产物在 dist/）
python scripts/build.py

# 跑仿真回归（23 个用例，不碰真机）
sh scripts/sim/run.sh
```

CI（GitHub Actions）会在每次 push / PR 上自动：构建 zip → 校验 CRC 与逐文件 sha256 → 跑仿真回归 → 校验模块 zip 结构。
打 tag（`v4.2.0`）会自动构建并把 zip 挂到 **Releases** 上。

---

## 八、安全须知

- 这个模块**默认是关的**，装完不会自动开调试口（启用模块才会自动对齐开）。
- 默认端口 53857（可改）；**任何能连上你 Wi-Fi 的人都能用 adb 连你的手机**，请在可信网络下使用。
- 不需要了请 `ctl.sh off` 或禁用模块，别只是断开电脑。
- 卸载时不会替你改动你自己手动开的调试开关（原状态会保留）。

## 九、许可

MIT，见 [LICENSE](LICENSE)。设备上的个人数据一律不入库；仿真台里的 IP 是 RFC 5737 文档保留段（`192.0.2.10`），不是真实地址。
