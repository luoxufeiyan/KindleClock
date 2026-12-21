#!/bin/sh
# ============================================================
#  KindleClock 天气模块
#  从 Open-Meteo 取天气（免费、无需 API key）
#  输出一行: 图标名|英文天气|最高温|最低温
#  例: sun|Clear|5|-2
# ============================================================

PATH=/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/bin
export PATH

SELF=$(cd "$(dirname "$0")" && pwd)
DIR=$(cd "$SELF/.." && pwd)
[ -f "$DIR/config.conf" ] && . "$DIR/config.conf"

: "${WEATHER_LAT:=36.08}"
: "${WEATHER_LON:=120.38}"
: "${WEATHER_DAY:=tomorrow}"
: "${WEATHER_CURL_OPTS:=-sk --max-time 20}"

if [ "$WEATHER_DAY" = "today" ]; then
    idx=1
else
    idx=2
fi

url="https://api.open-meteo.com/v1/forecast?latitude=${WEATHER_LAT}&longitude=${WEATHER_LON}&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=3"

j=$(curl $WEATHER_CURL_OPTS "$url" 2>/dev/null)
[ -z "$j" ] && exit 1

codes=$(printf '%s' "$j" | sed -n 's/.*"weather_code":\[\([^]]*\)\].*/\1/p')
maxs=$(printf '%s' "$j" | sed -n 's/.*"temperature_2m_max":\[\([^]]*\)\].*/\1/p')
mins=$(printf '%s' "$j" | sed -n 's/.*"temperature_2m_min":\[\([^]]*\)\].*/\1/p')
[ -z "$codes" ] && exit 1

c=$(printf '%s' "$codes" | cut -d, -f$idx)
mx=$(printf '%s' "$maxs" | cut -d, -f$idx)
mn=$(printf '%s' "$mins" | cut -d, -f$idx)

mx=$(awk -v v="$mx" 'BEGIN{printf "%.0f", v}')
mn=$(awk -v v="$mn" 'BEGIN{printf "%.0f", v}')

case "$c" in
    0)              icon=sun;    word="Clear" ;;
    1)              icon=partly; word="Mostly Clear" ;;
    2)              icon=partly; word="Partly Cloudy" ;;
    3)              icon=cloudy; word="Overcast" ;;
    45|48)          icon=fog;    word="Fog" ;;
    51|53|55|56|57) icon=rain;   word="Drizzle" ;;
    61|63|65|66|67) icon=rain;   word="Rain" ;;
    71|73|75|77)    icon=snow;   word="Snow" ;;
    80|81|82)       icon=rain;   word="Showers" ;;
    85|86)          icon=snow;   word="Snow Showers" ;;
    95|96|99)       icon=storm;  word="Thunderstorm" ;;
    *)              icon=cloudy; word="Cloudy" ;;
esac

printf '%s|%s|%s|%s\n' "$icon" "$word" "$mx" "$mn"
