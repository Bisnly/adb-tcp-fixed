#!/system/bin/sh
# adb_tcp_fixed v4.0 · 控制入口（WebUI / action.sh 共用）
# 用法：sh ctl.sh status | on | off | toggle
#
# 设计要点（v3 踩过的坑，全部保留）：
#   1. 开启：先落端口再开开关，adbd 第一次起就带 TCP 监听
#   2. 关闭：绝不用 ctl.restart（会把 adbd 又拉回来），只在 framework 没停时 ctl.stop
#   3. 所有输出都是 KEY=VALUE，给 WebUI 直接解析

PATH=/system/bin:/system/xbin:$PATH

MODDIR=${0%/*}
PORT=${ADB_TCP_PORT:-53857}
PROP="$MODDIR/module.prop"
# 状态/日志路径可覆盖：默认值与原来完全一致（设备上行为不变），
# 覆盖后脚本才能在 PC 上跑仿真回归（CI 里没有 /data/adb）。
BASE=${ADB_TCP_BASE:-/data/adb}
LOGDIR=${ADB_TCP_LOGDIR:-/data/local/tmp}
STATE="$BASE/adb_tcp_fixed.state"
LOG="$LOGDIR/adb_tcp_fixed.log"

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') [ctl:$1] $2" >> "$LOG" 2>/dev/null
}

wlan_ip() {
    ip -4 addr show wlan0 2>/dev/null | awk '/inet /{print $2}' | cut -d/ -f1 | head -1
}

adb_state() { settings get global adb_enabled 2>/dev/null; }

set_desc() {
    [ -f "$PROP" ] || return 0
    if [ "$1" = "on" ]; then
        new="description=调试已开启（USB + 无线 ${PORT}）｜模块开关=调试开关｜点 WebUI / 「执行」热切换"
    else
        new="description=调试已关闭｜模块开关=调试开关｜点 WebUI / 「执行」热切换"
    fi
    sed -i "s#^description=.*#${new}#" "$PROP" 2>/dev/null
}

do_on() {
    # 🔴 v4.1 关键修正
    # 原来用 setprop ctl.start / ctl.restart adbd —— 这是错的：
    #   ctl.* 属性只有 init 上下文能写，root shell（u:r:magisk:s0 / u:r:shell:s0）
    #   写进去会被 SELinux 静默拒绝（无报错、无效果）。
    #   表现就是：端口设了、adb_enabled 也写了，但 adbd 从没重启，TCP 不监听。
    # 正确做法：用 framework 开关制造一次真正的 stop→start，
    #   system_server 自己有 init 权限，会按新端口拉起 adbd。
    echo "STEP=1/4 打开开发者选项"
    settings put global development_settings_enabled 1 2>/dev/null

    echo "STEP=2/4 先关调试（让 framework 停 adbd）"
    settings put global adb_enabled 0 2>/dev/null
    sleep 1

    echo "STEP=3/4 写入端口 $PORT"
    setprop persist.adb.tcp.port "$PORT" 2>/dev/null
    setprop service.adb.tcp.port "$PORT" 2>/dev/null

    echo "STEP=4/4 再开调试（framework 按新端口启动 adbd）"
    settings put global adb_enabled 1 2>/dev/null

    i=0
    while [ "$i" -lt 12 ]; do
        [ "$(getprop init.svc.adbd)" = "running" ] && break
        sleep 1
        i=$((i + 1))
    done
    sleep 1

    echo on > "$STATE" 2>/dev/null
    set_desc on
    if [ "$(getprop init.svc.adbd)" = "running" ]; then
        echo "RESULT=adbd 已启动，等待 1~2 秒后即可 connect"
    else
        echo "RESULT=adbd 未启动！adb_enabled=$(adb_state) adbd=$(getprop init.svc.adbd)"
    fi
    log on "adb_enabled=$(adb_state) tcp=$(getprop service.adb.tcp.port) adbd=$(getprop init.svc.adbd)"
}

do_off() {
    echo "STEP=1/2 关闭调试开关"
    settings put global adb_enabled 0 2>/dev/null
    sleep 1

    echo "STEP=2/2 清空端口"
    setprop persist.adb.tcp.port "" 2>/dev/null
    setprop service.adb.tcp.port "" 2>/dev/null

    i=0
    while [ "$i" -lt 8 ]; do
        [ "$(getprop init.svc.adbd)" != "running" ] && break
        sleep 1
        i=$((i + 1))
    done

    echo off > "$STATE" 2>/dev/null
    set_desc off
    if [ "$(getprop init.svc.adbd)" = "running" ]; then
        echo "RESULT=adbd 仍在运行（framework 未停住），端口已清空"
    else
        echo "RESULT=adbd 已停止"
    fi
    log off "adb_enabled=$(adb_state) tcp=$(getprop service.adb.tcp.port) adbd=$(getprop init.svc.adbd)"
}

is_on() {
    [ "$(adb_state)" = "1" ] \
        && [ "$(getprop service.adb.tcp.port)" = "$PORT" ] \
        && [ "$(getprop init.svc.adbd)" = "running" ]
}

do_status() {
    if [ -e "$MODDIR/disable" ]; then mod=off; else mod=on; fi
    echo "ADB=$(adb_state)"
    echo "TCP=$(getprop service.adb.tcp.port)"
    echo "PERSIST=$(getprop persist.adb.tcp.port)"
    echo "ADBD=$(getprop init.svc.adbd)"
    echo "MOD=$mod"
    echo "IP=$(wlan_ip)"
    echo "PORT=$PORT"
    if is_on; then echo "STATE=on"; else echo "STATE=off"; fi
}

case "$1" in
    status) do_status ;;
    on)     do_on;  do_status ;;
    off)    do_off; do_status ;;
    toggle)
        if is_on; then do_off; else do_on; fi
        do_status
        ;;
    *)
        echo "usage: $0 status|on|off|toggle"
        exit 1
        ;;
esac
