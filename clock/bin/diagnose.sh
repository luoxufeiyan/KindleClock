#!/bin/sh
# ============================================================
#  KindleClock 诊断：逐项检查依赖与配置
# ============================================================

PATH=/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/bin
export PATH

SELF=$(cd "$(dirname "$0")" && pwd)
DIR=$(cd "$SELF/.." && pwd)
[ -f "$DIR/config.conf" ] && . "$DIR/config.conf"
: "${TZ_OFFSET:=CST-8}"; export TZ="$TZ_OFFSET"

echo "===== 基础环境 ====="
echo "date      : $(date '+%Y-%m-%d %H:%M:%S %Z')"
echo "kernel    : $(uname -r)"
echo "config    : $DIR/config.conf"
[ -f "$DIR/config.conf" ] && echo "            OK" || echo "            缺失（使用内置默认值）"

echo
echo "===== 命令 ====="
for c in curl eips ntpdate stop start; do
    p=$(command -v "$c" 2>/dev/null)
    [ -n "$p" ] && echo "$c: $p" || echo "$c: 未找到"
done

echo
echo "===== fbink ====="
FB=""
for p in /mnt/us/extensions/MRInstaller/bin/PW2/fbink \
         /mnt/us/extensions/MRInstaller/bin/K5/fbink \
         /mnt/us/libkh/bin/fbink; do
    [ -x "$p" ] && { FB="$p"; break; }
done
if [ -n "$FB" ]; then
    echo "path: $FB"
    "$FB" -V 2>/dev/null | head -n 6
else
    echo "未找到 fbink"
fi

echo
echo "===== 屏幕 ====="
echo "rotate      : $(cat /sys/class/graphics/fb0/rotate 2>/dev/null)"
echo "virtual_size: $(cat /sys/class/graphics/fb0/virtual_size 2>/dev/null)"

echo
echo "===== 触摸设备 ====="
for d in /sys/class/input/event*/device/name; do
    [ -e "$d" ] || continue
    echo "$(basename "$(dirname "$d")"): $(cat "$d" 2>/dev/null)"
done

echo
echo "===== 字体 ====="
for f in "$TIME_FONT" "$DATE_FONT" "$WEATHER_FONT"; do
    [ -f "$f" ] && echo "OK   $f" || echo "缺失 $f"
done

echo
echo "===== 天气 ====="
out=$(sh "$SELF/weather.sh" 2>&1)
echo "结果: ${out:-（失败）}"

echo
echo "===== 校时 ====="
sh "$SELF/ntp.sh" 2>&1

echo
echo "===== 图标 ====="
ls -1 "$DIR/icons" 2>/dev/null | tr '\n' ' '
echo
