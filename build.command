#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
output="$PWD/build"
app="$output/RetinaDesk.app"
mkdir -p "$output"
exec 9>>"$output/.build.lock"
if [[ -x /usr/bin/lockf ]]; then
    /usr/bin/lockf -t 30 9
else
    /usr/bin/perl -MFcntl=:flock -e 'open(my $fd, ">&=9") or die $!; alarm 30; flock($fd, LOCK_EX) or die $!;'
fi

if [[ -e "$app" || -L "$app" ]]; then
    if [[ -L "$app" || "$(/usr/bin/plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist" 2>/dev/null || true)" != local.retinadesk.app ]]; then
        echo "构建目录中已有同名文件，请另行保存后重试：$app" >&2
        exit 1
    fi
fi

stage="$(mktemp -d "$output/.retinadesk-build.XXXXXXXX")"
cleanup() {
    if [[ -d "$stage/previous.app" && ! -e "$app" ]]; then
        mv "$stage/previous.app" "$app" || { echo "旧版本保存在 $stage/previous.app" >&2; return; }
    fi
    rm -rf "$stage"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

new="$stage/RetinaDesk.app"
mkdir -p "$new/Contents/MacOS"
/usr/bin/plutil -lint Info.plist
cp Info.plist "$new/Contents/Info.plist"
/usr/bin/xcrun --sdk macosx clang -arch arm64 -arch x86_64 -fobjc-arc -Wall -Wextra -O2 -mmacosx-version-min=14.0 \
    Sources/main.m Sources/ScreenClient.m Sources/VirtualScreen.m -framework Cocoa -framework CoreGraphics \
    -o "$new/Contents/MacOS/RetinaDesk"
/usr/bin/xcrun lipo "$new/Contents/MacOS/RetinaDesk" -verify_arch arm64 x86_64
/usr/bin/codesign --force --sign - --timestamp=none "$new"
/usr/bin/codesign --verify --all-architectures --strict "$new"
if [[ -d "$app" ]]; then mv "$app" "$stage/previous.app"; fi
mv "$new" "$app"
echo "构建完成：$app"
