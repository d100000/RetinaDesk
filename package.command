#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

./build.command
dist="$PWD/dist"
mkdir -p "$dist"
stage="$(mktemp -d "$dist/.package.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
trap 'exit 1' HUP INT TERM

name="RetinaDesk-4K-Mac"
payload="$stage/$name"
mkdir "$payload"
/usr/bin/ditto build/RetinaDesk.app "$payload/RetinaDesk.app"
cp Install.command Uninstall.command UU远程高清.command 使用说明.txt "$payload/"
chmod 755 "$payload/"*.command
/usr/bin/codesign --verify --strict --all-architectures "$payload/RetinaDesk.app"
/usr/bin/ditto -c -k --keepParent "$payload" "$stage/$name.zip"
/usr/bin/unzip -tq "$stage/$name.zip"
mv -f "$stage/$name.zip" "$dist/$name.zip"
printf '可分发的 Mac 安装包已生成：%s\n' "$dist/$name.zip"
