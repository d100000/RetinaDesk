#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

dist="$PWD/dist"
name="RetinaDesk-4K-Mac"
archive="$dist/$name.zip"
if [[ ! -f "$archive" ]]; then
    ./package.command
fi

stage="$(mktemp -d "$dist/.dmg.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
trap 'exit 1' HUP INT TERM
/usr/bin/ditto -x -k "$archive" "$stage"
payload="$stage/$name"
app="$payload/RetinaDesk.app"
for entry in Install.command Uninstall.command UU远程高清.command; do
    [[ -f "$payload/$entry" && -x "$payload/$entry" ]] || {
        echo "安装包中缺少可执行脚本 $entry" >&2
        exit 1
    }
done
[[ -f "$payload/使用说明.txt" ]]
/usr/bin/codesign --verify --strict --all-architectures "$app"
/usr/bin/lipo "$app/Contents/MacOS/RetinaDesk" -verify_arch arm64 x86_64
version="$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
image="RetinaDesk-$version-Mac.dmg"
/usr/bin/hdiutil create -srcfolder "$payload" -volname "RetinaDesk $version" \
    -fs HFS+ -format UDZO -nospotlight "$stage/$image"
/usr/bin/hdiutil verify "$stage/$image"
mv -f "$stage/$image" "$dist/$image"
printf 'Mac 安装盘已生成：%s\n' "$dist/$image"
