# KindleClock

A minimalist always-on desk clock for jailbroken Kindle e-readers. It draws directly to the e-ink framebuffer through FBInk, runs as a KUAL extension, and stops on a short press of the power button, restoring the stock interface.

![KindleClock screenshot](docs/screenshot.png)

## Features

- Large TrueType time display, designed for landscape orientation
- Date line with a configurable format
- Tomorrow's or today's weather from Open-Meteo, with seven hand-drawn 128 px icons: sun, partly cloudy, overcast, fog, rain, snow, storm
- Battery percentage in the bottom-left corner
- Scheduled frontlight: dim during the day, brighter at night
- NTP synchronization at startup and every 24 hours
- Optional charge management that keeps the battery between 20% and 80%
- Clean exit on a short power-button press: restores screen rotation, frontlight, and charging state, then restarts the stock UI

## Requirements

- A jailbroken Kindle Paperwhite 2. The project was developed and tested on a PW2 running firmware build `041-juno_1003_pinot_wario-338320` (2019).
- KUAL
- MRInstaller, which provides a working `fbink` build for the PW2. The default search path is `/mnt/us/extensions/MRInstaller/bin/PW2/fbink`.
- Wi-Fi access for weather and time synchronization.

Other Kindle models may work, but the framebuffer path, font paths, and charger sysfs node are model-specific. See the porting notes below.

## Installation

1. Connect the Kindle over USB, or use scp.
2. Copy the `clock` directory to `/mnt/us/extensions/`, so that `/mnt/us/extensions/clock/menu.json` exists.
3. Eject the device.
4. Open KUAL and select Clock -> Start clock.

To stop the clock, tap anywhere on the screen. The script restores the stock UI automatically.

An SSH session is not required. KUAL runs extensions as root.

## Configuration

All options live in `clock/config.conf`. Restart the extension after editing.

| Key | Default | Description |
|---|---|---|
| `TZ_OFFSET` | `CST-8` | POSIX timezone used for date and time rendering |
| `TIME_FONT` | `Futura-Bold.ttf` | Font file for the clock digits |
| `TIME_PX` | `350` | Font size in pixels; 350-370 fits four digits on a PW2 |
| `TIME_TOP` / `TIME_BOTTOM` | `60` / `310` | Vertical margins reserved around the time area |
| `DATE_FONT` | `Helvetica_LT_65_Medium.ttf` | Font for the date line |
| `DATE_PX` | `72` | Date font size |
| `DATE_FORMAT` | `+%Y-%m-%d %a` | `date(1)` format string |
| `WEATHER_ENABLE` | `1` | Enable the weather row |
| `WEATHER_LAT` / `WEATHER_LON` | `39.90` / `116.40` | Location sent to Open-Meteo |
| `WEATHER_DAY` | `tomorrow` | `tomorrow` or `today` |
| `WEATHER_REFRESH_MIN` | `30` | Refresh interval in minutes |
| `WEATHER_ICON` | `128` | Icon size in pixels |
| `NTP_ON_START` | `1` | Synchronize the clock during startup |
| `NTP_EVERY_HOURS` | `24` | Periodic resync interval; `0` disables it |
| `GUI_MODE` | `stop` | Exit behavior: `stop` restarts the framework (boot splash); `freeze` freezes the window manager and restores a framebuffer snapshot (no splash) |
| `ROTATE` | `0` | Framebuffer rotation while the clock runs (`0` landscape) |
| `GUI_ROTATE` | `3` | Rotation restored to the stock UI (`3` portrait) |
| `EXIT_ON_POWER` | `1` | Short press of the power button exits |
| `POWER_DEV` | auto | Power-key event device; detected from `max77696-onkey` when empty |
| `BATTERY_SHOW` | `1` | Show the battery percentage |
| `FL_ENABLE` | `1` | Enable the day and night frontlight schedule |
| `FL_DAY` / `FL_NIGHT` | `3` / `8` | Frontlight intensity (0-24) |
| `FL_DAY_START` / `FL_NIGHT_START` | `7` / `19` | Hour at which the day and night values take effect |
| `BATTERY_MANAGE` | `1` | Enable charge management |
| `BATTERY_START_PCT` / `BATTERY_STOP_PCT` | `20` / `80` | Charge window |

## How it works

- `clock.sh` stops the stock framework (`lab126_gui`), rotates the framebuffer, and paints the screen with FBInk.
- A small loop redraws the time once per minute and clears only the changed region, which avoids full-screen flashes. A full refresh happens at the top of each hour.
- `weather.sh` fetches a forecast from Open-Meteo every 30 minutes and selects one of the bundled 128 px PNG icons.
- `ntp.sh` calls `ntpdate` against a list of servers and falls back to the HTTP `Date` header if NTP is blocked.
- A background loop reads 16-byte input events from the power-key device (`event0`) and exits when it sees `EV_KEY` / `KEY_POWER` (116) with value `1`. The power-key node is not grabbed by the X server, so this stays reliable while the stock UI is stopped. If the watcher dies, the main loop restarts it.

## Notes and caveats

- **Charge management is restored on exit.** The script writes `allow_charging` under `/sys/devices/system/wario_charger/`. On a clean exit it writes `1` back. After a crash, power loss, or `kill -9`, the flag may remain `0`, which looks like the Kindle no longer charges. Fix it with:

  ```
  echo 1 > /sys/devices/system/wario_charger/wario_charger0/allow_charging
  ```

- **The frontlight schedule only runs while the clock runs.** On exit the previous intensity is restored, so the device behaves like a normal e-reader again.
- **No services or startup hooks are installed.** Everything lives in `/mnt/us/extensions/clock/` and only runs when started from KUAL.
- **`GUI_MODE=freeze`** keeps the framework running instead of stopping it. It saves the current framebuffer before drawing and restores it on exit, so the home screen comes back in about a second with no boot animation. Tested on firmware 5.10.3. If the UI ever looks incomplete after exiting, switch back to `stop`.
- **Landscape margins matter.** FBInk applies margins to the rotated framebuffer. Values copied from a portrait layout will truncate the text.
- Tested with FBInk 1.23.2 Modular.

## Porting notes

- `fbink` is auto-detected in several known locations. Set `FBINK_PATH` in `config.conf` if your build lives elsewhere.
- Font paths under `/usr/java/lib/fonts/` vary between firmware versions.
- The charger sysfs node (`wario_charger0`) is specific to the PW2. If it does not exist, charge management is skipped automatically.
- The touch device is detected by name (`zforce`, `cytts`, `elan`, and others). Set `TOUCH_DEV` manually if detection fails.

## File layout

```
clock/
  menu.json            KUAL menu entry
  config.xml           KUAL extension descriptor
  config.conf          user configuration
  bin/clock.sh         main loop and rendering
  bin/weather.sh       Open-Meteo client and icon selection
  bin/ntp.sh           time synchronization
  bin/preview.sh       preview mode without a permanent install
  bin/diagnose.sh      environment diagnostics
  icons/*.png          weather icons
docs/
  screenshot.png       device screenshot
  icons.png            icon set preview
```

## License

Released under the MIT License. See [LICENSE](LICENSE).
