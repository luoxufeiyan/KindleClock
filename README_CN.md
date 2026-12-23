# KindleClock

一个给已越狱 Kindle 电子书阅读器用的常亮桌面时钟。它通过 FBInk 直接写电子墨水屏的 framebuffer，以 KUAL 扩展的形式运行，短按电源键退出并恢复原生界面。

![KindleClock 截图](docs/screenshot.png)

## 功能

- 大号 TrueType 时间显示，为横屏排版设计
- 日期行，格式可配置
- 来自 Open-Meteo 的明日或今日天气，配七枚手绘 128 px 图标：晴、多云、阴、雾、雨、雪、雷雨
- 左下角显示电池百分比
- 背光按时段调节：白天暗、夜间亮
- 启动时校时，之后每 24 小时自动重新校时
- 可选的充电管理，把电量控制在 20% 到 80% 之间
- 短按电源键干净退出：恢复屏幕方向、背光和充电状态，然后重启原生界面

## 环境要求

- 已越狱的 Kindle Paperwhite 2。项目在该机型固件 `041-juno_1003_pinot_wario-338320`（2019 年构建）上开发和测试。
- KUAL
- MRInstaller，它提供可在 PW2 上运行的 `fbink`。默认搜索路径是 `/mnt/us/extensions/MRInstaller/bin/PW2/fbink`。
- Wi-Fi 网络，用于获取天气和校时。

其他 Kindle 机型可能也能用，但 framebuffer 路径、字体路径和充电节点因机型而异，请参考文末的移植说明。

## 安装

1. 用 USB 连接 Kindle，或使用 scp。
2. 把 `clock` 目录复制到 `/mnt/us/extensions/`，确保存在 `/mnt/us/extensions/clock/menu.json`。
3. 弹出设备。
4. 打开 KUAL，选择 Clock -> Start clock。

退出时钟时，在屏幕上任意位置点一下即可，脚本会自动恢复原生界面。

不需要 SSH。KUAL 以 root 权限运行扩展。

## 配置

所有选项都在 `clock/config.conf` 中，修改后重启扩展生效。

| 配置项 | 默认值 | 说明 |
|---|---|---|
| `TZ_OFFSET` | `CST-8` | 用于日期和时间渲染的 POSIX 时区 |
| `TIME_FONT` | `Futura-Bold.ttf` | 时间数字使用的字体文件 |
| `TIME_PX` | `350` | 字号（像素）；在 PW2 上 350-370 可容纳四位数字 |
| `TIME_TOP` / `TIME_BOTTOM` | `60` / `310` | 时间区域上下保留的边距 |
| `DATE_FONT` | `Helvetica_LT_65_Medium.ttf` | 日期行字体 |
| `DATE_PX` | `72` | 日期字号 |
| `DATE_FORMAT` | `+%Y-%m-%d %a` | `date(1)` 格式字符串 |
| `WEATHER_ENABLE` | `1` | 是否显示天气行 |
| `WEATHER_LAT` / `WEATHER_LON` | `39.90` / `116.40` | 发送给 Open-Meteo 的经纬度 |
| `WEATHER_DAY` | `tomorrow` | `tomorrow` 或 `today` |
| `WEATHER_REFRESH_MIN` | `30` | 刷新间隔（分钟） |
| `WEATHER_ICON` | `128` | 图标边长（像素） |
| `NTP_ON_START` | `1` | 启动时是否校时 |
| `NTP_EVERY_HOURS` | `24` | 周期重校间隔；设为 `0` 关闭 |
| `GUI_MODE` | `stop` | 退出方式：`stop` 重启框架（有启动动画）；`freeze` 冻结窗口管理器并恢复画面快照（无动画） |
| `ROTATE` | `0` | 时钟运行时的 framebuffer 旋转（`0` 为横屏） |
| `GUI_ROTATE` | `3` | 退出后恢复给原生界面的旋转（`3` 为竖屏） |
| `EXIT_ON_POWER` | `1` | 短按电源键退出 |
| `POWER_DEV` | 自动 | 电源键事件设备；留空时自动查找 `max77696-onkey` |
| `BATTERY_SHOW` | `1` | 是否显示电池百分比 |
| `FL_ENABLE` | `1` | 是否启用昼夜背光计划 |
| `FL_DAY` / `FL_NIGHT` | `3` / `8` | 背光亮度（0-24） |
| `FL_DAY_START` / `FL_NIGHT_START` | `7` / `19` | 白天与夜间亮度生效的整点 |
| `BATTERY_MANAGE` | `1` | 是否启用充电管理 |
| `BATTERY_START_PCT` / `BATTERY_STOP_PCT` | `20` / `80` | 充电区间 |

## 工作原理

- `clock.sh` 停止原生框架（`lab126_gui`），旋转 framebuffer，然后用 FBInk 绘制屏幕。
- 主循环每分钟重绘一次时间，只清除变化的区域，避免整屏闪烁；整点会做一次全刷。
- `weather.sh` 每 30 分钟从 Open-Meteo 拉取预报，并挑选对应的 128 px PNG 图标。
- `ntp.sh` 依次调用 `ntpdate` 请求多个服务器，NTP 被屏蔽时回退到 HTTP `Date` 响应头。
- 后台循环从电源键设备（`event0`）读取 16 字节输入事件，检测到 `EV_KEY` / `KEY_POWER`（116）、value 为 `1` 时退出。电源键节点不会被 X 服务抓取，因此原生界面停止时依然可靠；监听进程意外退出时主循环会自动重启它。

## 注意事项

- **充电管理会在退出时还原。** 脚本会写 `/sys/devices/system/wario_charger/` 下的 `allow_charging`，正常退出时写回 `1`。如果发生崩溃、断电或 `kill -9`，该标志可能停留在 `0`，表现为 Kindle 插电不充电。修复命令：

  ```
  echo 1 > /sys/devices/system/wario_charger/wario_charger0/allow_charging
  ```

- **背光计划只在时钟运行时生效。** 退出时会恢复运行前的亮度，设备回到普通电纸书状态。
- **不安装任何服务或开机自启。** 所有内容都在 `/mnt/us/extensions/clock/` 下，只有从 KUAL 启动时才运行。
- **`GUI_MODE=freeze`** 不停框架，而是冻结窗口管理器，并在启动前保存 framebuffer、退出时写回，所以主页约 1 秒就能恢复，没有启动动画。已在 5.10.3 固件测试。如果退出后界面有缺块，切回 `stop` 即可。
- **横屏边距很关键。** FBInk 的边距作用在旋转后的 framebuffer 上，直接套用竖屏参数会导致文字被截断。
- 使用 FBInk 1.23.2 Modular 测试通过。

## 移植说明

- `fbink` 会在多个已知路径中自动查找；如果不在这些位置，请在 `config.conf` 中设置 `FBINK_PATH`。
- `/usr/java/lib/fonts/` 下的字体路径因固件版本而异。
- 充电节点（`wario_charger0`）是 PW2 特有的；节点不存在时会自动跳过充电管理。
- 触摸设备按名称识别（`zforce`、`cytts`、`elan` 等）。识别失败时可手动设置 `TOUCH_DEV`。

## 文件结构

```
clock/
  menu.json            KUAL 菜单入口
  config.xml           KUAL 扩展描述文件
  config.conf          用户配置
  bin/clock.sh         主循环与绘制
  bin/weather.sh       Open-Meteo 客户端与图标选择
  bin/ntp.sh           时间同步
  bin/preview.sh       预览模式，无需正式安装
  bin/diagnose.sh      环境诊断
  icons/*.png          天气图标
docs/
  screenshot.png       设备截图
  icons.png            图标预览
```

## 许可证

本项目采用 MIT 许可证，详见 [LICENSE](LICENSE)。
