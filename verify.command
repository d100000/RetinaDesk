#!/bin/zsh
set -eu
cd -- "${0:A:h}"
mkdir -p build
check_executable=$(mktemp build/.retinadesk-check.XXXXXXXX)
trap 'rm -f -- "$check_executable"' EXIT
/usr/bin/xcrun clang -fobjc-arc -Wall -Wextra -O2 \
    -framework Cocoa -framework CoreGraphics \
    Sources/check.m Sources/ScreenClient.m Sources/VirtualScreen.m -o "$check_executable"
chmod 755 "$check_executable"
mv -f -- "$check_executable" build/retinadesk-check
exec ./build/retinadesk-check "$@"
