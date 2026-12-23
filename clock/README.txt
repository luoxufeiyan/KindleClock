KindleClock v2.1
===============

Kindle PW2 桌面时钟：横屏大号时间 + 日期 + 明日天气（图标 + 英文）
短按电源键退出，退出后自动恢复 Kindle 界面。

------------------------------------------------------------
一、安装
------------------------------------------------------------
1. 把整个 clock 文件夹拷到 Kindle 的 extensions 目录：

   /mnt/us/extensions/clock/
       config.conf      <- 所有配置都在这里
       config.xml
       menu.json
       README.txt
       bin/
           clock.sh     主程序（start / stop / preview）
           weather.sh   天气抓取（Open-Meteo，免 API key）
           ntp.sh       校时（多个 NTP + HTTP 兜底）
           diagnose.sh  诊断
           preview.sh   预览（= clock.sh preview）
       icons/           天气图标（8 位灰度 PNG，eips 可读）

2. 在 Kindle 上：KUAL -> Clock -> Start clock

   或者 SSH 直接跑：
   sh /mnt/us/extensions/clock/bin/clock.sh start

3. 退出：短按一下电源键，或 KUAL -> Stop clock

------------------------------------------------------------
二、配置（config.conf）
------------------------------------------------------------
改完重新启动时钟生效。

时区      TZ_OFFSET="CST-8"                    中国标准时间
时间      TIME_FONT / TIME_PX / TIME_TOP / TIME_BOTTOM
          默认 Futura Bold 350px，横屏居中偏上
日期      DATE_FONT / DATE_PX / DATE_TOP / DATE_BOTTOM / DATE_FORMAT
          默认 Helvetica 72px，格式 2026-12-20 Sun
天气      WEATHER_ENABLE=1
          WEATHER_LAT / WEATHER_LON    默认青岛城阳 36.08 / 120.38
          WEATHER_DAY                  tomorrow（默认）或 today
          WEATHER_REFRESH_MIN          刷新间隔，默认 30 分钟
          WEATHER_PX / WEATHER_TOP / WEATHER_BOTTOM / WEATHER_ICON / WEATHER_GAP
校时      NTP_SERVERS="ntp1.aliyun.com ntp2.aliyun.com pool.ntp.org"
          NTP_TIMEOUT / HTTP_TIME_FALLBACK
          NTP_EVERY_HOURS=24   运行中每 24 小时自动重校（0=只在启动时校）
电池      BATTERY_MANAGE=1
          BATTERY_START_PCT=20   低于等于此电量开始充电
          BATTERY_STOP_PCT=80    达到此电量停止充电
          BATTERY_CHARGE_NODE    PW2 充电开关节点，缺省自动跳过
行为      GUI_MODE=stop     # stop=退出重启框架（有动画）/ freeze=冻结WM+恢复快照（无动画）
          ROTATE=0（横屏）/ 3（竖屏）
          GUI_ROTATE=3   退出后恢复给 Kindle 界面的方向（保持 3，别改）
          EXIT_ON_POWER=1  短按电源键退出
高级      FBINK_PATH / POWER_DEV 留空自动查找
          SCREEN_W / SCREEN_H

换城市：只改 WEATHER_LAT / WEATHER_LON 两个数。
查坐标：https://open-meteo.com/ 首页输入城市名即可。

------------------------------------------------------------
三、天气图标说明
------------------------------------------------------------
eips 只认「8 位灰度 PNG」，所以 icons/ 里是 PNG，不是 GIF/SVG。
新增图标：96x96 或 112x112 的灰度 PNG，白底黑图，文件名对应
weather.sh 里的 icon 名（sun / partly / cloudy / fog / rain / snow / storm）。

------------------------------------------------------------
三、电池管理（长期插电）
------------------------------------------------------------
PW2 的充电 IC 通过 wario charger 节点开放开关：
    /sys/devices/system/wario_charger/wario_charger0/allow_charging
    1 = 允许充电，0 = 停止充电

时钟每 60 秒检查一次电量：
    电量 >= BATTERY_STOP_PCT 且正在充 -> allow_charging=0（停充）
    电量 <= BATTERY_START_PCT 且已停充 -> allow_charging=1（恢复充电）

默认 20% 起充、100% 停充，形成 20-100 的循环。
注意：
- 停充后设备转为电池供电，会缓慢掉电到 20% 再充；
- 电池 STATUS 状态位的更新会比 allow_charging 慢，属正常；
- 换机型/换固件时，如果这个节点不存在，BATTERY_MANAGE 自动失效，
  时钟本身不受影响。
- 想临时看状态：clock.sh status
- 想立刻手动执行一次判断：clock.sh battery

------------------------------------------------------------
四、常见问题
------------------------------------------------------------
0) 启动/退出时屏幕闪一下 Kindle 树或 "last Mode setup"
   这是框架（lab126_gui）被停掉/拉起的启动画面，不是设备重启。
   时钟运行期间框架是停的，退出后会自动拉起。

1) 启动后白屏 / 没有内容
   说明文字被边距裁掉了。检查：TOP + BOTTOM + 字高 <= 横屏高度 758。
   （v1.0 就栽在这：竖屏的 560 底边距拿到横屏用，只剩 168px 可画。）

2) 日期行显示的时间不对
   设备时间可能没同步：sh bin/ntp.sh 手动跑一次看输出。

3) KUAL 里看不到 Clock
   扩展目录必须同时有 menu.json 和 config.xml。

4) 屏幕不刷新 / 冻住
   可能被系统休眠了。脚本启动时会 preventScreenSaver=1 并写
   /sys/power/wake_lock；如果仍会睡，检查日志。

5) 电池一直 100% 不降
   可能 BATTERY_CHARGE_NODE 不存在（换机型）或没有写权限。
   用 clock.sh status 看 allow 值；clock.sh battery 手动跑一次判断。

6) 看日志
   /mnt/us/extensions/clock/clock.log

------------------------------------------------------------
五、日志与状态文件
------------------------------------------------------------
clock.log             运行日志（含每次天气结果与图标坐标）
/tmp/clock.lock/      运行锁（pid）
/tmp/clock.stop       退出标记
/tmp/clock.weather_last  上次成功的天气（抓取失败时用它顶上）

------------------------------------------------------------
六、版本
------------------------------------------------------------
v2.1  周期校时（NTP_EVERY_HOURS）、电池充放电管理（20%-100% 循环）、
      battery/status 子命令
v2.0  配置化（config.conf）、天气（Open-Meteo）、NTP 多源 + HTTP 兜底、
      局部刷新（只擦时间区/天气区）、图标 PNG + eips
v1.0  Futura 横屏版
v2.5  电源键退出（触摸方案在 Xorg 抓取 event 设备时不可靠）
v0.3  TrueType + 点击退出
v0.2  PW2 fbink 路径 + 点击退出
v0.1  首版
