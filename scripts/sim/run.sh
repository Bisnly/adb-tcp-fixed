#!/bin/sh
# ctl.sh 本地仿真回归（mock settings/getprop/setprop/ip，不碰真机）
cd "$(dirname "$0")" || exit 1
BASE=$(pwd)
export PATH="$BASE/bin:$PATH"
# 让 ctl.sh 把状态/日志写进沙箱，而不是设备的 /data/adb
export ADB_TCP_BASE="$BASE/data/adb"
export ADB_TCP_LOGDIR="$BASE/data/local/tmp"
mkdir -p "$ADB_TCP_BASE" "$ADB_TCP_LOGDIR"
# 永远测仓库里的当前 ctl.sh：先同步副本，避免仿真台测到过期源码
cp "$BASE/../../ctl.sh" "$BASE/module/ctl.sh"
CTL="$BASE/module/ctl.sh"
PASS=0; FAIL=0

kv() { sh "$CTL" status | sed -n "s/^$1=//p"; }

chk() { # chk 名称 期望 实际
    if [ "$2" = "$3" ]; then
        PASS=$((PASS+1)); printf 'PASS  %-34s = %s\n' "$1" "$3"
    else
        FAIL=$((FAIL+1)); printf 'FAIL  %-34s 期望[%s] 实际[%s]\n' "$1" "$2" "$3"
    fi
}

reset() {
    echo null > "$BASE/state/adb_enabled"
    echo stopped > "$BASE/state/adbd"
    : > "$BASE/state/tcp"; : > "$BASE/state/tcpp"
    rm -f "$BASE/module/disable"
}

echo "=== 用例 1：初始状态 ==="
reset
chk "初始 STATE" off "$(kv STATE)"
chk "初始 ADB"   null "$(kv ADB)"
chk "初始 MOD"   on  "$(kv MOD)"
chk "初始 IP"    192.0.2.10 "$(kv IP)"

echo "=== 用例 2：on ==="
sh "$CTL" on >/dev/null
chk "on 后 ADB"   1 "$(kv ADB)"
chk "on 后 TCP"   53857 "$(kv TCP)"
chk "on 后 PERSIST" 53857 "$(kv PERSIST)"
chk "on 后 ADBD"  running "$(kv ADBD)"
chk "on 后 STATE" on "$(kv STATE)"

echo "=== 用例 3：off ==="
sh "$CTL" off >/dev/null
chk "off 后 ADB"   0 "$(kv ADB)"
chk "off 后 TCP"   "" "$(kv TCP)"
chk "off 后 ADBD"  stopped "$(kv ADBD)"
chk "off 后 STATE" off "$(kv STATE)"

echo "=== 用例 4：toggle off->on ==="
sh "$CTL" toggle >/dev/null
chk "toggle1 STATE" on "$(kv STATE)"
chk "toggle1 ADBD"  running "$(kv ADBD)"

echo "=== 用例 5：toggle on->off ==="
sh "$CTL" toggle >/dev/null
chk "toggle2 STATE" off "$(kv STATE)"
chk "toggle2 ADBD"  stopped "$(kv ADBD)"

echo "=== 用例 6：模块 disable 标记 ==="
reset
touch "$BASE/module/disable"
chk "disable 后 MOD" off "$(kv MOD)"
rm -f "$BASE/module/disable"

echo "=== 用例 7：幂等（连点两次 on）==="
reset
sh "$CTL" on >/dev/null
sh "$CTL" on >/dev/null
chk "双 on 后 STATE" on "$(kv STATE)"
chk "双 on 后 ADBD"  running "$(kv ADBD)"

echo "=== 用例 8：description 写入 ==="
sh "$CTL" on >/dev/null
chk "desc 含 已开启" 1 "$(grep -c '调试已开启' "$BASE/module/module.prop")"
sh "$CTL" off >/dev/null
chk "desc 含 已关闭" 1 "$(grep -c '调试已关闭' "$BASE/module/module.prop")"

echo "=== 用例 9：非法参数 ==="
sh "$CTL" bogus >/dev/null 2>&1
chk "非法参数 exit" 1 "$?"

echo ""
echo "结果：PASS=$PASS  FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
