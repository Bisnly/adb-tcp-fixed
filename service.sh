#!/system/bin/sh
# adb_tcp_fixed v3.0 · 兜底（正常不执行任何动作）
# 真正的开关联动由 /data/adb/service.d/adb_tcp_fixed_watch.sh 负责，
# 那个脚本在模块目录之外，模块被禁用时依然运行。
#
# 本文件只在守护脚本缺失时兜底一次（开机按模块状态对齐），
# 避免守护脚本没部署成功时模块彻底失效。

PATH=/system/bin:/system/xbin:$PATH

MODDIR=${0%/*}
PORT=53857
LOG=/data/local/tmp/adb_tcp_fixed.log
STATE=/data/adb/adb_tcp_fixed.state
WATCH=/data/adb/service.d/adb_tcp_fixed_watch.sh

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') [service] $*" >> "$LOG" 2>/dev/null; }

[ -f "$WATCH" ] && exit 0

log "watch script missing -> fallback apply"

i=0
while [ "$i" -lt 40 ]; do
    [ "$(getprop sys.boot_completed)" = "1" ] && break
    sleep 3
    i=$((i + 1))
done

# v4.1：不写 ctl.*（root shell 无 init 权限，会被 SELinux 静默拒绝）。
# 用 framework 的 adb_enabled 0→1 触发一次真正的 adbd 重启。
settings put global development_settings_enabled 1 2>/dev/null
settings put global adb_enabled 0 2>/dev/null
sleep 1
setprop persist.adb.tcp.port "$PORT"
setprop service.adb.tcp.port "$PORT"
settings put global adb_enabled 1 2>/dev/null
sleep 3

echo on > "$STATE" 2>/dev/null
log "fallback ON adb_enabled=$(settings get global adb_enabled) tcp=$(getprop service.adb.tcp.port) adbd=$(getprop init.svc.adbd)"
