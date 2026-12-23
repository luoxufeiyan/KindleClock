#!/bin/sh
# ============================================================
#  KindleClock v2.7
#  可配置 Kindle 桌面时钟：横屏大号时间 + 日期 + 明日天气
#  用法: clock.sh start | stop | preview
#  配置: ../config.conf
# ============================================================

PATH=/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/bin
export PATH

SELF=$(cd "$(dirname "$0")" && pwd)
DIR=$(cd "$SELF/.." && pwd)

# start / preview 先脱离当前会话后台运行（KUAL 或 SSH 退出都不会杀掉它）
case "$1" in
    start|preview)
        if command -v setsid >/dev/null 2>&1; then
            setsid sh -c 'exec sh "$0" --detached "$1"' "$SELF/clock.sh" "$1" </dev/null >>"$DIR/clock.out" 2>&1 &
            exit 0
        fi
        ;;
esac
[ "$1" = "--detached" ] && shift
[ -f "$DIR/config.conf" ] && . "$DIR/config.conf"

# ---------- 默认值（config.conf 没写时生效） ----------
: "${TZ_OFFSET:=CST-8}"
export TZ="$TZ_OFFSET"

: "${TIME_FONT:=/usr/java/lib/fonts/Futura-Bold.ttf}"
: "${TIME_PX:=350}"
: "${TIME_TOP:=60}"
: "${TIME_BOTTOM:=310}"

: "${DATE_FONT:=/usr/java/lib/fonts/Helvetica_LT_65_Medium.ttf}"
: "${DATE_PX:=72}"
: "${DATE_TOP:=450}"
: "${DATE_BOTTOM:=226}"
: "${DATE_FORMAT:=+%Y-%m-%d %a}"

: "${ROTATE:=0}"
: "${GUI_ROTATE:=3}"
: "${SCREEN_W:=1024}"
: "${SCREEN_H:=758}"

: "${WEATHER_ENABLE:=1}"
: "${WEATHER_DAY:=tomorrow}"
: "${WEATHER_FONT:=$DATE_FONT}"
: "${WEATHER_PX:=50}"
: "${WEATHER_TOP:=628}"
: "${WEATHER_BOTTOM:=70}"
: "${WEATHER_ICON:=128}"
: "${WEATHER_GAP:=16}"
: "${WEATHER_REFRESH_MIN:=30}"

: "${BATTERY_SHOW:=1}"
: "${BATTERY_FONT:=$DATE_FONT}"
: "${BATTERY_PX:=34}"
: "${BATTERY_LEFT:=24}"
: "${BATTERY_TOP:=700}"
: "${BATTERY_BOTTOM:=20}"

: "${FL_ENABLE:=1}"
: "${FL_DAY:=3}"
: "${FL_NIGHT:=14}"
: "${FL_DAY_START:=7}"
: "${FL_NIGHT_START:=19}"

: "${NTP_ON_START:=1}"
: "${NTP_EVERY_HOURS:=24}"
: "${BATTERY_MANAGE:=1}"
: "${BATTERY_START_PCT:=20}"
: "${BATTERY_STOP_PCT:=100}"
: "${BATTERY_CHARGE_NODE:=/sys/devices/system/wario_charger/wario_charger0}"
: "${GUI_MODE:=stop}"
FB_DUMP="/var/tmp/kindleclock-fb.dump"
: "${EXIT_ON_POWER:=1}"
: "${POWER_DEV:=}"

: "${LOG_FILE:=$DIR/clock.log}"
: "${LOCK_DIR:=/tmp/clock.lock}"
: "${STOP_FLAG:=/tmp/clock.stop}"
: "${NTP_DONE:=/tmp/clock.ntp_done}"
: "${NTP_RUNNING:=/tmp/clock.ntp_running}"
: "${ICON_DIR:=$DIR/icons}"

FBINK=""
WATCHER_PID=""
SAVED_ROTATE=""
CLEANED=""
ROT_FILE=/sys/class/graphics/fb0/rotate

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >>"$LOG_FILE"; }

# ---------- 基础工具 ----------
find_fbink() {
    if [ -n "${FBINK_PATH:-}" ] && [ -x "$FBINK_PATH" ]; then
        FBINK="$FBINK_PATH"; return 0
    fi
    for p in \
        /mnt/us/extensions/MRInstaller/bin/PW2/fbink \
        /mnt/us/extensions/MRInstaller/bin/K5/fbink \
        /mnt/us/libkh/bin/fbink \
        /mnt/us/linkss/bin/fbink ; do
        if [ -x "$p" ]; then FBINK="$p"; return 0; fi
    done
    p=$(find /mnt/us -name fbink -type f 2>/dev/null | head -n 1)
    if [ -n "$p" ]; then FBINK="$p"; return 0; fi
    return 1
}

get_rotate() { cat "$ROT_FILE" 2>/dev/null | tr -d ' \n'; }

set_rotate() {
    [ -w "$ROT_FILE" ] || return 0
    echo "$1" > "$ROT_FILE" 2>/dev/null
}

# 用 eips 画白矩形做局部清除（不动屏幕其他地方）
clear_rect() { # x y w h
    eips -d l=ff,w=$3,h=$4 -x "$1" -y "$2" >/dev/null 2>&1
}

# ---------- 绘制 ----------
draw_time() { # 文本 [flash]
    if [ "$2" = "flash" ]; then
        "$FBINK" -q -f -t regular="$TIME_FONT",px=$TIME_PX,top=$TIME_TOP,bottom=$TIME_BOTTOM,left=0,right=0 -m "$1" >>"$LOG_FILE" 2>&1
    else
        "$FBINK" -q -t regular="$TIME_FONT",px=$TIME_PX,top=$TIME_TOP,bottom=$TIME_BOTTOM,left=0,right=0 -m "$1" >>"$LOG_FILE" 2>&1
    fi
}

draw_date() {
    clear_rect 0 "$DATE_TOP" "$SCREEN_W" $((SCREEN_H - DATE_TOP - DATE_BOTTOM + 8))
    "$FBINK" -q -t regular="$DATE_FONT",px=$DATE_PX,top=$DATE_TOP,bottom=$DATE_BOTTOM,left=0,right=0 -m "$(date "$DATE_FORMAT")" >>"$LOG_FILE" 2>&1
}

draw_weather() {
    [ "$WEATHER_ENABLE" = "1" ] || return 0

    out=$(sh "$SELF/weather.sh" 2>/dev/null)
    [ -z "$out" ] && out=$(cat /tmp/clock.weather_last 2>/dev/null)
    if [ -z "$out" ]; then log "weather: no data"; return 1; fi
    echo "$out" > /tmp/clock.weather_last

    icon=$(echo "$out" | cut -d'|' -f1)
    word=$(echo "$out" | cut -d'|' -f2)
    mx=$(echo "$out" | cut -d'|' -f3)
    mn=$(echo "$out" | cut -d'|' -f4)

    if [ "$WEATHER_DAY" = "today" ]; then label="Today"; else label="Tomorrow"; fi
    text="$label  $word  ${mx}°/${mn}°"

    # 清天气区域（含图标位置）
    clear_rect 0 $((WEATHER_TOP - 8)) "$SCREEN_W" $((SCREEN_H - WEATHER_TOP - WEATHER_BOTTOM + 16))

    # 先画文字并读出实际左边距，图标贴在它左侧
    left=$("$FBINK" -v -t regular="$WEATHER_FONT",px=$WEATHER_PX,top=$WEATHER_TOP,bottom=$WEATHER_BOTTOM,left=$((WEATHER_ICON + WEATHER_GAP)),right=0 -m "$text" 2>&1 | sed -n 's/.*from LEFT: \([0-9]*\),.*/\1/p' | head -n 1)
    [ -z "$left" ] && left=$((SCREEN_W / 2 - 190))

    ix=$((left - WEATHER_ICON - WEATHER_GAP))
    [ "$ix" -lt 4 ] && ix=4
    iy=$((WEATHER_TOP + (SCREEN_H - WEATHER_TOP - WEATHER_BOTTOM) / 2 - WEATHER_ICON / 2))

    if [ -f "$ICON_DIR/$icon.png" ]; then
        eips -g "$ICON_DIR/$icon.png" -x "$ix" -y "$iy" -f >/dev/null 2>&1
    fi
    log "weather: $text | icon=$icon at=${ix},${iy}"
}

# ---------- 电池管理 ----------
battery_tick() {
    [ "$BATTERY_MANAGE" = "1" ] || return 0
    node="$BATTERY_CHARGE_NODE/allow_charging"
    [ -w "$node" ] || return 0

    cap=$(cat /sys/class/power_supply/max77696-battery/capacity 2>/dev/null)
    [ -z "$cap" ] && return 0
    allow=$(cat "$node" 2>/dev/null)

    if [ "$cap" -ge "$BATTERY_STOP_PCT" ] && [ "$allow" = "1" ]; then
        echo 0 > "$node" 2>/dev/null && log "battery: ${cap}% -> stop charging"
    elif [ "$cap" -le "$BATTERY_START_PCT" ] && [ "$allow" = "0" ]; then
        echo 1 > "$node" 2>/dev/null && log "battery: ${cap}% -> start charging"
    fi
}

# ---------- 电量显示 ----------
draw_battery() {
    [ "$BATTERY_SHOW" = "1" ] || return 0
    cap=$(cat /sys/class/power_supply/max77696-battery/capacity 2>/dev/null)
    [ -z "$cap" ] && return 0
    suf=""
    [ "$(cat "$BATTERY_CHARGE_NODE/charging" 2>/dev/null)" = "1" ] && suf="+"
    state="${cap}${suf}"
    [ "$state" = "${LAST_BAT_STATE:-}" ] && [ "$1" != "force" ] && return 0

    clear_rect 0 $((BATTERY_TOP - 6)) 260 $((SCREEN_H - BATTERY_TOP - BATTERY_BOTTOM + 12))
    "$FBINK" -q -t regular="$BATTERY_FONT",px=$BATTERY_PX,top=$BATTERY_TOP,bottom=$BATTERY_BOTTOM,left=$BATTERY_LEFT,right=0 "BAT ${cap}%${suf}" >>"$LOG_FILE" 2>&1
    LAST_BAT_STATE="$state"
}

# ---------- 背光 ----------
fl_tick() {
    [ "$FL_ENABLE" = "1" ] || return 0
    h=$(date +%H)
    h=${h#0}; [ -z "$h" ] && h=0
    if [ "$h" -ge "$FL_DAY_START" ] && [ "$h" -lt "$FL_NIGHT_START" ]; then
        want="$FL_DAY"
    else
        want="$FL_NIGHT"
    fi
    cur=$(lipc-get-prop com.lab126.powerd flIntensity 2>/dev/null)
    [ "$cur" = "$want" ] && return 0
    lipc-set-prop com.lab126.powerd flIntensity "$want" >/dev/null 2>&1
    log "frontlight: ${cur:-?} -> $want (hour $h)"
}

# ---------- 电源键监听 ----------
# 找电源键设备：max77696-onkey
find_power_dev() {
    [ -n "${POWER_DEV:-}" ] && [ -e "$POWER_DEV" ] && return 0
    for d in /sys/class/input/event*/device/name; do
        [ -e "$d" ] || continue
        n=$(cat "$d" 2>/dev/null)
        case "$n" in
            *onkey*|*Onkey*|*power*|*Power*)
                POWER_DEV="/dev/input/$(basename "$(dirname "$(dirname "$d")")")"
                return 0 ;;
        esac
    done
    return 1
}

# 监听电源键：EV_KEY(0x01) / KEY_POWER(116=0x74) / value=1
power_watch() {
    while :; do
        hex=$(dd if="$POWER_DEV" bs=16 count=1 2>/dev/null | hexdump -v -e '16/1 "%02X"')
        [ -z "$hex" ] && { log "power watcher: read failed"; sleep 2; continue; }
        [ ${#hex} -lt 32 ] && continue
        t=$(printf '%s' "$hex" | cut -c17-20)
        c=$(printf '%s' "$hex" | cut -c21-24)
        v=$(printf '%s' "$hex" | cut -c25-32)
        if [ "$t" = "0100" ] && [ "$c" = "7400" ] && [ "$v" = "01000000" ]; then
            log "power key pressed"
            touch "$STOP_FLAG"
            return 0
        fi
    done
}

start_watcher() {
    [ "$EXIT_ON_POWER" = "1" ] || return 0
    if ! find_power_dev; then log "power: device not found"; return 1; fi
    power_watch &
    WATCHER_PID=$!
    log "power watcher: $POWER_DEV (pid $WATCHER_PID)"
}

# ---------- 恢复 ----------
do_cleanup() {
    [ -n "$CLEANED" ] && return 0
    CLEANED=1

    [ -n "$WATCHER_PID" ] && kill "$WATCHER_PID" 2>/dev/null

    lipc-set-prop com.lab126.powerd preventScreenSaver 0 >/dev/null 2>&1
    # 短按电源键可能让设备进入休眠，退出时唤醒它
    lipc-set-prop com.lab126.powerd wakeUp 1 >/dev/null 2>&1

    # 恢复背光到启动前的值，别把电纸书模式搞太亮
    case "${FL_ORIG:-}" in
        ''|*[!0-9]*) ;;
        *) lipc-set-prop com.lab126.powerd flIntensity "$FL_ORIG" >/dev/null 2>&1 ;;
    esac

    # 恢复充电：BATTERY_MANAGE 可能把 allow_charging 写成了 0
    if [ "$BATTERY_MANAGE" = "1" ]; then
        chg_node="$BATTERY_CHARGE_NODE/allow_charging"
        if [ -e "$chg_node" ] && [ "$(cat "$chg_node" 2>/dev/null)" != "1" ]; then
            echo 1 > "$chg_node" 2>/dev/null
            log "restore: allow_charging=1"
        fi
    fi

    now=$(get_rotate)
    if [ "$now" != "$GUI_ROTATE" ]; then
        set_rotate "$GUI_ROTATE"
        sleep 1
    fi

    if [ "$GUI_MODE" = "freeze" ]; then
        # 唤醒窗口管理器，再让主页重画；没有进程重启，所以没有启动动画
        [ "$AWESOME_STOPPED" = "1" ] && killall -CONT awesome 2>/dev/null
        if [ "$FB_SAVED" = "1" ] && [ -f "$FB_DUMP" ]; then
            cat "$FB_DUMP" > /dev/fb0 2>/dev/null
            rm -f "$FB_DUMP"
        fi
        [ "$PILLOW_DISABLED" = "1" ] && lipc-set-prop com.lab126.pillow disableEnablePillow enable >/dev/null 2>&1
        lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home >/dev/null 2>&1
        log "gui: freeze restored"
    else
        start lab126_gui >/dev/null 2>&1
    fi
    [ -e /sys/power/wake_unlock ] && echo kindleclock > /sys/power/wake_unlock 2>/dev/null

    rm -rf "$LOCK_DIR"
    rm -f "$STOP_FLAG" "$NTP_RUNNING"
    log "stopped"
}

# ---------- 启动 ----------
prepare_screen() {
    SAVED_ROTATE=$(get_rotate)
    FL_ORIG=$(lipc-get-prop com.lab126.powerd flIntensity 2>/dev/null)
    AWESOME_STOPPED=""
    PILLOW_DISABLED=""
    if [ "$GUI_MODE" = "freeze" ]; then
        # KOReader 方式：不动框架，只冻结窗口管理器并隐藏 pillow
        # 如果框架当前是停的（比如上一次 stop 模式退出），先拉起来，否则退出时没有界面可恢复
        if ! initctl status lab126_gui 2>/dev/null | grep -q "start/running"; then
            start lab126_gui >/dev/null 2>&1
            sleep 5
            log "gui: framework was stopped, started for freeze mode"
        fi
        # 先把当前画面存下来，退出时写回，状态栏/标题栏才不会缺块
        cat /dev/fb0 > "$FB_DUMP" 2>/dev/null && FB_SAVED=1
        killall -STOP awesome 2>/dev/null && AWESOME_STOPPED=1
        lipc-set-prop com.lab126.pillow disableEnablePillow disable >/dev/null 2>&1 && PILLOW_DISABLED=1
        log "gui: freeze (awesome=${AWESOME_STOPPED:-no} pillow=${PILLOW_DISABLED:-no})"
    else
        stop lab126_gui >/dev/null 2>&1
    fi
    sleep 1
    set_rotate "$ROTATE"
    sleep 1
    lipc-set-prop com.lab126.powerd preventScreenSaver 1 >/dev/null 2>&1
    fl_tick
    lipc-set-prop com.lab126.powerd preventSuspend 1 >/dev/null 2>&1
    # 设备如果还停在屏保状态，模拟一次电源键把它叫醒
    if [ "$(lipc-get-prop com.lab126.powerd state 2>/dev/null)" != "active" ]; then
        lipc-set-prop com.lab126.powerd powerButton 1 >/dev/null 2>&1
        sleep 1
        log "wake at start"
    fi
    [ -e /sys/power/wake_lock ] && echo kindleclock > /sys/power/wake_lock 2>/dev/null
    "$FBINK" -q -c -f
    # 校时放后台：先把屏幕画出来，同步完成后再重画
    rm -f "$NTP_DONE"
    if [ "$NTP_ON_START" = "1" ]; then
        ( sh "$SELF/ntp.sh" >>"$LOG_FILE" 2>&1; touch "$NTP_DONE" ) &
    fi
}

draw_all() {
    draw_time "$(date +%H:%M)" flash
    draw_date
    draw_weather
    draw_battery force
}

start_clock() {
    mkdir -p "$LOCK_DIR" 2>/dev/null
    if [ -f "$LOCK_DIR/pid" ]; then
        p=$(cat "$LOCK_DIR/pid" 2>/dev/null)
        if [ -n "$p" ] && kill -0 "$p" 2>/dev/null; then
            echo "already running (pid $p)"; exit 0
        fi
    fi
    echo $$ > "$LOCK_DIR/pid"
    rm -f "$STOP_FLAG"

    if ! find_fbink; then log "start: fbink not found"; echo "fbink not found"; exit 1; fi
    log "start: fbink=$FBINK"

    trap do_cleanup EXIT INT TERM

    prepare_screen
    draw_all
    battery_tick
    LAST_NTP=$(date +%s)
    start_watcher

    LAST_HM=$(date +%H:%M)
    LAST_D=$(date +%Y-%m-%d)
    LAST_WX=$(date +%s)
    log "loop begin"

    while :; do
        # 电源键监听存活检查：意外退出就重启监听（设备重新枚举等情况）
        if [ "$EXIT_ON_POWER" = "1" ] && [ -n "$WATCHER_PID" ] && ! kill -0 "$WATCHER_PID" 2>/dev/null; then
            if [ ! -f "$STOP_FLAG" ]; then
                log "power watcher died, restarting"
                start_watcher
            fi
        fi
        [ -f "$STOP_FLAG" ] && break

        hm=$(date +%H:%M)
        if [ "$hm" != "$LAST_HM" ]; then
            clear_rect 0 "$TIME_TOP" "$SCREEN_W" $((SCREEN_H - TIME_TOP - TIME_BOTTOM))
            if [ "$(date +%M)" = "00" ]; then
                draw_time "$hm" flash
            else
                draw_time "$hm"
            fi
            LAST_HM="$hm"
        fi

        d=$(date +%Y-%m-%d)
        if [ "$d" != "$LAST_D" ]; then
            draw_date
            LAST_D="$d"
        fi

        if [ -f "$NTP_DONE" ]; then
            rm -f "$NTP_DONE"
            hm=$(date +%H:%M)
            clear_rect 0 "$TIME_TOP" "$SCREEN_W" $((SCREEN_H - TIME_TOP - TIME_BOTTOM))
            draw_time "$hm" flash
            draw_date
            LAST_HM="$hm"
            LAST_D=$(date +%Y-%m-%d)
            log "ntp synced, redrawn"
        fi

        TICK=$(( ${TICK:-0} + 1 ))

        # 每 NTP_EVERY_HOURS 小时自动重校（默认 24h）
        if [ "$NTP_ON_START" = "1" ] && [ "$NTP_EVERY_HOURS" -gt 0 ]; then
            now=$(date +%s)
            if [ $((now - ${LAST_NTP:-0})) -ge $((NTP_EVERY_HOURS * 3600)) ] && [ ! -f "$NTP_RUNNING" ]; then
                touch "$NTP_RUNNING"
                ( sh "$SELF/ntp.sh" >>"$LOG_FILE" 2>&1; rm -f "$NTP_RUNNING"; touch "$NTP_DONE" ) &
                LAST_NTP=$now
                log "periodic ntp sync"
            fi
        fi

        # 每分钟检查一次电量
        if [ $((TICK % 60)) -eq 0 ]; then
            battery_tick
            draw_battery
            fl_tick
        fi

        if [ $((TICK % 30)) -eq 0 ]; then
            lipc-set-prop com.lab126.powerd preventScreenSaver 1 >/dev/null 2>&1
            st=$(lipc-get-prop com.lab126.powerd state 2>/dev/null)
            if [ "$st" != "active" ]; then
                lipc-set-prop com.lab126.powerd powerButton 1 >/dev/null 2>&1
                sleep 1
                log "wake from $st"
                clear_rect 0 "$TIME_TOP" "$SCREEN_W" $((SCREEN_H - TIME_TOP - TIME_BOTTOM))
                draw_time "$(date +%H:%M)" flash
                draw_date
                draw_weather
                LAST_HM=$(date +%H:%M)
            fi
        fi

        if [ "$WEATHER_ENABLE" = "1" ]; then
            now=$(date +%s)
            if [ $((now - LAST_WX)) -ge $((WEATHER_REFRESH_MIN * 60)) ]; then
                draw_weather
                LAST_WX=$(date +%s)
            fi
        fi

        sleep 1
    done
}

preview_clock() {
    if ! find_fbink; then echo "fbink not found"; exit 1; fi
    trap do_cleanup EXIT INT TERM
    prepare_screen
    draw_all
    battery_tick
    LAST_NTP=$(date +%s)
    start_watcher
    i=0
    while [ $i -lt 40 ]; do
        [ -f "$STOP_FLAG" ] && break
        sleep 1; i=$((i + 1))
    done
}

stop_clock() {
    if [ -f "$LOCK_DIR/pid" ]; then
        p=$(cat "$LOCK_DIR/pid" 2>/dev/null)
        touch "$STOP_FLAG"
        i=0
        while [ $i -lt 12 ] && [ -n "$p" ] && kill -0 "$p" 2>/dev/null; do
            sleep 0.5; i=$((i + 1))
        done
        if [ -n "$p" ] && kill -0 "$p" 2>/dev/null; then
            # 按进程组发信号，连同触摸监听/校时子进程一起收掉
            kill -TERM -"$p" 2>/dev/null || kill -TERM "$p" 2>/dev/null
            sleep 2
            if kill -0 "$p" 2>/dev/null; then
                kill -KILL -"$p" 2>/dev/null || kill -KILL "$p" 2>/dev/null
            fi
        fi
        rm -rf "$LOCK_DIR"
    else
        # 没在运行也把界面恢复，避免黑屏/白屏卡住
        now=$(get_rotate)
        [ "$now" != "3" ] && { set_rotate 3; sleep 1; }
        start lab126_gui >/dev/null 2>&1
    fi
    rm -f "$STOP_FLAG"
    echo stopped
}

case "$1" in
    start)   start_clock ;;
    preview) preview_clock ;;
    stop)    stop_clock ;;
    battery) battery_tick
             echo "capacity=$(cat /sys/class/power_supply/max77696-battery/capacity 2>/dev/null)% allow=$(cat "$BATTERY_CHARGE_NODE/allow_charging" 2>/dev/null)" ;;
    status)  echo "time     : $(date '+%Y-%m-%d %H:%M:%S %Z')"
             echo "battery  : $(cat /sys/class/power_supply/max77696-battery/capacity 2>/dev/null)% allow=$(cat "$BATTERY_CHARGE_NODE/allow_charging" 2>/dev/null)"
             echo "powerd   : $(lipc-get-prop com.lab126.powerd state 2>/dev/null)"
             echo "rotate   : $(cat /sys/class/graphics/fb0/rotate 2>/dev/null)"
             echo "ntp      : every ${NTP_EVERY_HOURS}h" ;;
    *) echo "usage: $0 start|stop|preview|battery|status"; exit 1 ;;
esac
