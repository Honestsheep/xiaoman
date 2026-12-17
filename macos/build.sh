#!/bin/bash
set -e
cd "$(dirname "$0")"

APP="build/小满.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# Apple 芯片和 Intel 各编一份，再合成一个通用二进制
echo "编译 arm64…"
swiftc -O -whole-module-optimization \
  -target arm64-apple-macos13.0 \
  -framework AppKit \
  -o "$APP/Contents/MacOS/XiaoMan-arm64" \
  Sources/*.swift

echo "编译 x86_64…"
swiftc -O -whole-module-optimization \
  -target x86_64-apple-macos13.0 \
  -framework AppKit \
  -o "$APP/Contents/MacOS/XiaoMan-x86_64" \
  Sources/*.swift

lipo -create "$APP/Contents/MacOS/XiaoMan-arm64" "$APP/Contents/MacOS/XiaoMan-x86_64" \
  -output "$APP/Contents/MacOS/XiaoMan"
rm -f "$APP/Contents/MacOS/XiaoMan-arm64" "$APP/Contents/MacOS/XiaoMan-x86_64"

cp Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources/texts"
cp Resources/texts/*.json "$APP/Contents/Resources/texts/"
cp Resources/icon.icns "$APP/Contents/Resources/"

# 本地调试用 ad-hoc 签名；对外发布要换成 Developer ID + 公证（见 README）
codesign --force --deep --sign - "$APP" 2>/dev/null || true

echo "完成：$APP"
file "$APP/Contents/MacOS/XiaoMan"
du -sh "$APP"
