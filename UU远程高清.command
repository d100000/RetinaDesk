#!/bin/zsh
set -eu
cd -- "${0:A:h}"
choice=${1:-}
if [[ -z "$choice" ]]; then
    print '选择这台 Mac 提供给 UU 的画面源：'
    print '  2　2K 高清　2560 × 1440 像素，1280 × 720 桌面'
    print '  4　4K 高清　3840 × 2160 像素，1920 × 1080 桌面'
    read -r 'choice?输入 2 或 4 并按回车：'
fi
case "${choice:l}" in
    2|2k) mode=2k ;;
    4|4k) mode=4k ;;
    *) print -u2 '请输入 2 或 4。'; exit 2 ;;
esac
binary="./RetinaDesk.app/Contents/MacOS/RetinaDesk"
if [[ ! -x "$binary" && -x ./build.command ]]; then
    binary="./build/RetinaDesk.app/Contents/MacOS/RetinaDesk"
    if [[ ! -x "$binary" ]]; then ./build.command; fi
fi
if [[ ! -x "$binary" ]]; then
    print -u2 '请完整解压安装包，保留 RetinaDesk.app 与本脚本在同一文件夹。'
    exit 1
fi
exec "$binary" --uu-source "$mode"
