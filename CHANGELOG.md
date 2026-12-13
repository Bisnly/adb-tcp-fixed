# 更新日志

## v4.2
- **默认端口随机化**：8964 → **53857**（可用环境变量 `ADB_TCP_PORT` 覆盖）。
  固定端口容易被扫到，随机化后默认端口不再是公开可猜的固定值。
- 移除仓库内的一切个人信息与具体机型痕迹（README / 注释 / 示例 IP 一律改用文档保留段）。
- `ctl.sh` 的状态与日志路径改为可用 `ADB_TCP_BASE` / `ADB_TCP_LOGDIR` 覆盖（默认值不变），
  使仿真回归能在 Linux CI 上运行。
- 打包固定 zip 的 `create_system=3`，Windows 与 Linux 构建产出**同一 sha256**，可直接核对 Release。

## v4.1（当前）
- `ctl.sh` 修正开启路径：不再用 root shell 写 `ctl.start/ctl.restart adbd`（SELinux 静默拒绝，adbd 根本不会重启），
  改为 `adb_enabled 0 → 写端口 → adb_enabled 1`，由 framework 按新端口拉起 adbd。
- `service.sh` 同步改为 framework 开关方式。
- 关闭路径明确**不使用** `ctl.restart adbd`（会把 adbd 重新拉起来），只在 framework 没停住时兜底 `ctl.stop`。
- 模块 `description` 写入实时状态。

## v4.0
- KsuWebUI 图形界面：状态卡片 + 一键开关 + 直接给出 `adb connect` 命令（IP 每次打开重读）。
- `action.sh`：Magisk 模块页「执行」按钮 = toggle。
- 固定端口 53857（原先 5555 容易被占用）。

## v3.x
- 模块开关 ↔ 开发者选项「USB 调试」双向联动（`/data/adb/service.d/` 常驻守护 + 边沿触发）。
- 开机对齐一次，并在 120 秒内持续对齐，防部分 ROM 开机回写。

## v1–v2
- 初版：开机设置 `service.adb.tcp.port`、写 `persist.adb.tcp.port`、拉起 adbd。
