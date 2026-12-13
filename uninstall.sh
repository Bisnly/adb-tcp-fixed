#!/system/bin/sh
# adb_tcp_fixed v4.0 · 卸载清理
# 原则：只清理本模块引入的东西，不动用户自己的调试开关

# 1) 停掉常驻守护（否则它会继续按旧状态改系统）
PIDF=/data/adb/adb_tcp_fixed_watch.pid
if [ -f "$PIDF" ]; then
    p=$(cat "$PIDF" 2>/dev/null)
    [ -n "$p" ] && kill "$p" 2>/dev/null
fi
pkill -f adb_tcp_fixed_watch 2>/dev/null

# 2) 移除守护脚本与遗留哨兵
rm -f /data/adb/service.d/adb_tcp_fixed_watch.sh 2>/dev/null
rm -f /data/adb/service.d/adb_tcp_state.sh 2>/dev/null

# 3) 清端口
setprop persist.adb.tcp.port "" 2>/dev/null
setprop service.adb.tcp.port "" 2>/dev/null
sleep 1

# 4) 用户自己开着调试 -> 重启 adbd 让它脱离 53857、回到 USB 模式
#    用户自己已关 -> 不要拉起 adbd
if [ "$(settings get global adb_enabled 2>/dev/null)" = "1" ]; then
    setprop ctl.restart adbd 2>/dev/null
else
    setprop ctl.stop adbd 2>/dev/null
fi

# 5) 清状态文件
rm -f /data/adb/adb_tcp_fixed.state 2>/dev/null
rm -f /data/adb/adb_tcp_fixed.last 2>/dev/null
rm -f "$PIDF" 2>/dev/null

exit 0
