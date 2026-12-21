#!/bin/sh
# ============================================================
#  KindleClock 校时模块
#  依次尝试 NTP 服务器；全失败时用 HTTP Date 头兜底
# ============================================================

PATH=/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/bin
export PATH

SELF=$(cd "$(dirname "$0")" && pwd)
DIR=$(cd "$SELF/.." && pwd)
[ -f "$DIR/config.conf" ] && . "$DIR/config.conf"

: "${NTP_SERVERS:=ntp1.aliyun.com ntp2.aliyun.com pool.ntp.org}"
: "${NTP_TIMEOUT:=8}"
: "${HTTP_TIME_FALLBACK:=1}"

if command -v ntpdate >/dev/null 2>&1; then
    for s in $NTP_SERVERS; do
        if ntpdate -t "$NTP_TIMEOUT" -b "$s" >/dev/null 2>&1; then
            echo "ntp ok: $s"
            exit 0
        fi
    done
else
    echo "ntpdate not found"
fi

if [ "$HTTP_TIME_FALLBACK" = "1" ]; then
    h=$(curl -sI --max-time 10 https://api.open-meteo.com/ 2>/dev/null | sed -n 's/^[Dd]ate: *//p' | tr -d '\r' | head -n 1)
    if [ -n "$h" ]; then
        # Sun, 20 Dec 2026 12:45:00 GMT
        set -- $(echo "$h" | tr -d ',')
        day=$2; mon=$3; yy=$4; tt=$5
        case "$mon" in
            Jan) mm=01 ;; Feb) mm=02 ;; Mar) mm=03 ;; Apr) mm=04 ;;
            May) mm=05 ;; Jun) mm=06 ;; Jul) mm=07 ;; Aug) mm=08 ;;
            Sep) mm=09 ;; Oct) mm=10 ;; Nov) mm=11 ;; Dec) mm=12 ;;
        esac
        if [ -n "$mm" ]; then
            if date -u -s "$yy-$mm-$day $tt" >/dev/null 2>&1; then
                echo "http time ok"
                exit 0
            fi
        fi
    fi
fi

echo "ntp failed"
exit 1
