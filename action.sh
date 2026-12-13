#!/system/bin/sh
# adb_tcp_fixed v4.0 · Magisk 模块列表「执行」按钮
# 点一下 = 立即开/关（热切换，不需要重启）
# 需要 Magisk 28.0+（本机 30.7 满足）才显示「执行」按钮
#
# 真正的逻辑在 ctl.sh，这里只做入口 + 守卫拉起

MODDIR=${0%/*}

echo "=================================="
echo " adb_tcp_fixed v4.0 · 调试开关"
echo "=================================="
echo ""

sh "$MODDIR/ctl.sh" toggle

echo ""
echo "提示：图形界面请用 KsuWebUI（io.github.a13e300.ksuwebui）打开本模块。"

# 守护进程若意外退出（被系统回收），这里顺手把它拉回来
WATCH=/data/adb/service.d/adb_tcp_fixed_watch.sh
PIDF=/data/adb/adb_tcp_fixed_watch.pid
p=$(cat "$PIDF" 2>/dev/null)
if [ -f "$WATCH" ] && { [ -z "$p" ] || ! kill -0 "$p" 2>/dev/null; }; then
    setsid sh "$WATCH" >/dev/null 2>&1 &
    echo ""
    echo "（守护进程未在运行，已重新拉起）"
fi
