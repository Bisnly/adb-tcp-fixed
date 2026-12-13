adb_tcp_fixed v4.0 · 无线调试热开关（固定端口 53857）
==========================================================

一、三种用法（任选，互不冲突）
------------------------------------
1) 图形界面（推荐）
   KsuWebUI（包名 io.github.a13e300.ksuwebui）里点本模块 → 看到状态卡片
   → 点「开启无线调试」/「关闭」→ 立即生效，无需重启。
   页面会直接给出电脑上要敲的 adb connect 命令，可一键复制。

2) Magisk 模块页的「执行」按钮
   Magisk 28.0 以上支持（需 28.0 以上）。点一下 = toggle 开/关。

3) 模块开关自动联动（v3 起就有）
   启用模块 → 5 秒内自动打开 USB 调试 + 无线端口 53857；
   禁用模块 → 5 秒内自动关闭。
   这个靠 /data/adb/service.d/adb_tcp_fixed_watch.sh 实现，
   它在模块目录之外，所以模块被禁用时它照样运行。

二、为什么 WebUI 能跑在 Magisk 上
------------------------------------
KsuWebUI Standalone（io.github.a13e300.ksuwebui）是 KernelSU WebUI 的独立实现，
官方声明适用于 Magisk / KernelSU / APatch。
它通过 libsu 以 root 读取本模块的 webroot/，并向页面注入 window.ksu 对象：
    ksu.exec(cmd, callback)  -> callback(code, stdout, stderr)
    ksu.toast(msg) / ksu.moduleInfo()
所以页面里点按钮，本质就是 root 执行 sh ctl.sh on|off。

首次打开 WebUI 会弹一次 root 授权，允许即可。

三、文件说明
------------------------------------
module.prop      模块信息（状态会写进 description）
service.sh       开机兜底（仅在守护脚本缺失时动作）
watch.sh         开关联动守护（装到 /data/adb/service.d/）
ctl.sh           真正的控制逻辑：status / on / off / toggle
action.sh        Magisk「执行」按钮入口
webroot/index.html  WebUI 界面（单文件，无外部依赖）
uninstall.sh     卸载清理

四、手动排查（电脑或终端里）
------------------------------------
sh /data/adb/modules/adb_tcp_fixed/ctl.sh status   # 看真实状态
sh /data/adb/modules/adb_tcp_fixed/ctl.sh on       # 手动开
sh /data/adb/modules/adb_tcp_fixed/ctl.sh off      # 手动关
cat /data/local/tmp/adb_tcp_fixed.log              # 操作日志
cat /data/adb/adb_tcp_fixed_watch.pid              # 守护进程 pid

五、注意事项
------------------------------------
- 关闭路径绝不用 ctl.restart adbd（它会把 adbd 又拉起来），
  只在 framework 没停住时用 ctl.stop。
- 手动在开发者选项里改开关，不会被守护脚本反复覆盖（边沿触发）。
- 不想要自动联动：删掉 /data/adb/service.d/adb_tcp_fixed_watch.sh 后重启即可，
  WebUI 与「执行」按钮仍然可用。
- 手机换 Wi-Fi / 重连后 IP 会变，WebUI 每次打开都会重新读当前 IP。
