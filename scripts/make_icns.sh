#!/bin/bash
# 生成 Resources/AppIcon.icns：先用 Swift 绘制 1024 PNG，再转各尺寸并打包
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$ROOT/build/icon"
mkdir -p "$TMP"
swiftc -O -swift-version 5 "$ROOT/scripts/make_icon.swift" -o "$TMP/make_icon"
"$TMP/make_icon" "$TMP/icon_1024.png"

ICONSET="$TMP/AppIcon.iconset"
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
SRC="$TMP/icon_1024.png"
sips -z 16 16 "$SRC" --out "$ICONSET/icon_16x16.png" >/dev/null
sips -z 32 32 "$SRC" --out "$ICONSET/icon_16x16@2x.png" >/dev/null
sips -z 32 32 "$SRC" --out "$ICONSET/icon_32x32.png" >/dev/null
sips -z 64 64 "$SRC" --out "$ICONSET/icon_32x32@2x.png" >/dev/null
sips -z 128 128 "$SRC" --out "$ICONSET/icon_128x128.png" >/dev/null
sips -z 256 256 "$SRC" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
sips -z 256 256 "$SRC" --out "$ICONSET/icon_256x256.png" >/dev/null
sips -z 512 512 "$SRC" --out "$ICONSET/icon_256x256@2x.png" >/dev/null
sips -z 512 512 "$SRC" --out "$ICONSET/icon_512x512.png" >/dev/null
cp "$SRC" "$ICONSET/icon_512x512@2x.png"
iconutil -c icns "$ICONSET" -o "$ROOT/Resources/AppIcon.icns"
echo "icon written: $ROOT/Resources/AppIcon.icns"
