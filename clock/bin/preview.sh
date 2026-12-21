#!/bin/sh
# 快速预览：画一次（约 40 秒后自动退出，点屏幕可提前退出）
# 实际逻辑都在 clock.sh preview 里，这里只是方便直接调用
exec sh "$(dirname "$0")/clock.sh" preview
