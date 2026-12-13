#!/system/bin/sh
# adb_tcp_fixed v3.0 · 模块开关 ↔ 调试开关 联动守护
# 安装位置：/data/adb/service.d/adb_tcp_fixed_watch.sh
# 由 Magisk 开机执行（目录在模块之外，不受本模块启用/禁用影响），自身转入后台。
#
# 为什么必须有它：
#   Magisk 的「启用/禁用模块」只是往模块目录写/删一个 disable 标记文件，
#   Magisk 本身不执行任何动作，官方语义就是"重启后生效"。
#   要让拨开关立刻反映到开发者选项里的「USB 调试」开关，
#   只能由模块之外的一个进程去轮询那个标记 —— 这就是本脚本。
#
# 行为：
#   - 开机后按模块状态对齐一次（并在此后 120 秒内持续对齐，防部分 ROM 开机回写）
#   - 之后只在「模块状态发生变化」时才动作（边沿触发），
#     所以你手动去开发者选项关掉调试，本脚本不会在 5 秒后又给你打开

PATH=/system/bin:/system/xbin:$PATH

BASE=${ADB_TCP_BASE:-/data/adb}
MODDIR=${ADB_TCP_MODDIR:-$BASE/modules/adb_tcp_fixed}
PORT=${ADB_TCP_PORT:-53857}
POLL=${ADB_TCP_POLL:-5}
GRACE=${ADB_TCP_GRACE:-120}
LOGDIR=${ADB_TCP_LOGDIR:-/data/local/tmp}
LOG=$LOGDIR/adb_tcp_fixed.log
LAST=$BASE/adb_tcp_fixed.last
STATE=$BASE/adb_tcp_fixed.state
SELF=${ADB_TCP_SELF:-/data/adb/service.d/adb_tcp_fixed_watch.sh}
PIDF=$BASE/adb_tcp_fixed_watch.pid

mkdir -p "$LOGDIR" 2>/dev/null

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') [$1] $2" >> "$LOG" 2>/dev/null; }

trim_log() {
    [ -f "$LOG" ] || return 0
    sz=$(wc -c < "$LOG" 2>/dev/null)
    [ -n "$sz" ] && [ "$sz" -gt 65536 ] && tail -n 200 "$LOG" > "$LOG.t" 2>/dev/null && mv "$LOG.t" "$LOG"
}

adb_state() { settings get global adb_enabled 2>/dev/null; }

do_on() {
    # v4.1：全部交给 ctl.sh（单一真相源）。
    # 关键点：ctl.sh 不再写 ctl.* 属性，改用 framework 的 adb_enabled 0→1
    # 制造一次真正的 stop→start —— root shell 写 ctl.* 会被 SELinux 静默拒绝。
    if [ -x "$MODDIR/ctl.sh" ]; then
        sh "$MODDIR/ctl.sh" on >/dev/null 2>&1
    else
        log apply "ctl.sh missing, fallback"
        settings put global development_settings_enabled 1 2>/dev/null
        settings put global adb_enabled 0 2>/dev/null
        sleep 1
        setprop persist.adb.tcp.port "$PORT" 2>/dev/null
        setprop service.adb.tcp.port "$PORT" 2>/dev/null
        settings put global adb_enabled 1 2>/dev/null
        sleep 3
    fi
}

do_off() {
    if [ -x "$MODDIR/ctl.sh" ]; then
        sh "$MODDIR/ctl.sh" off >/dev/null 2>&1
    else
        settings put global adb_enabled 0 2>/dev/null
        setprop persist.adb.tcp.port "" 2>/dev/null
        setprop service.adb.tcp.port "" 2>/dev/null
        sleep 2
    fi
}

# ---------- 启动器：不带 --loop 时把自己转入后台 ----------
if [ "$1" != "--loop" ]; then
    old=$(cat "$PIDF" 2>/dev/null)
    if [ -n "$old" ] && kill -0 "$old" 2>/dev/null; then
        log watch "already running pid=$old"
        exit 0
    fi
    if command -v setsid >/dev/null 2>&1; then
        setsid sh "$SELF" --loop >/dev/null 2>&1 &
    else
        ( sh "$SELF" --loop >/dev/null 2>&1 & )
    fi
    exit 0
fi

# ---------- 主循环 ----------
echo $$ > "$PIDF" 2>/dev/null
log watch "loop start pid=$$ moddir=$MODDIR poll=${POLL}s"

i=0
while [ "$i" -lt 90 ]; do
    [ "$(getprop sys.boot_completed)" = "1" ] && break
    sleep 2
    i=$((i + 1))
done
log watch "boot wait done (${i}x2s)"

first=1
grace=$(( $(date +%s 2>/dev/null || echo 0) + GRACE ))
miss=0

while :; do
    if [ ! -d "$MODDIR" ]; then
        miss=$((miss + 1))
        if [ "$miss" -ge 3 ]; then
            log watch "module dir gone x$miss -> exit"
            rm -f "$PIDF" 2>/dev/null
            exit 0
        fi
        sleep "$POLL"
        continue
    fi
    miss=0

    if [ -e "$MODDIR/disable" ] || [ -e "$MODDIR/remove" ]; then want=off; else want=on; fi
    last=$(cat "$LAST" 2>/dev/null)
    now=$(date +%s 2>/dev/null || echo 0)

    need=0
    [ "$want" != "$last" ] && need=1
    [ "$first" = "1" ] && need=1
    # 开机宽限期内：模块是 on 但系统被回写成 0，则持续纠正
    if [ "$now" -lt "$grace" ] && [ "$want" = "on" ] && [ "$(adb_state)" != "1" ]; then need=1; fi

    if [ "$need" = "1" ]; then
        first=0
        if [ "$want" = "on" ]; then do_on; else do_off; fi
        echo "$want" > "$LAST" 2>/dev/null
        echo "$want" > "$STATE" 2>/dev/null
        log apply "want=$want prev=$last adb_enabled=$(adb_state) tcp=$(getprop service.adb.tcp.port) adbd=$(getprop init.svc.adbd)"
        trim_log
    fi

    sleep "$POLL"
done
