#!/bin/bash
# 一键构建：编译 → 打包 .app → 签名（无需 Xcode）
# 优先使用本地自签名证书（scripts/setup_signing.sh 初始化），没有则回退 ad-hoc
# 用法：./build.sh          仅构建
#       ./build.sh --run    构建并启动
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="$ROOT/build"
APP_NAME="晚星输入法智能切换"
APP="$BUILD/$APP_NAME.app"
OLD_APP="$BUILD/InputSwitcher.app"
SIGN_ID="InputSwitcher Local Signer"
SIGN_KEYCHAIN="$HOME/Library/Keychains/InputSwitcherSigning.keychain-db"
PASS_FILE="$ROOT/scripts/signing-keychain.pass"

if ! command -v swiftc >/dev/null 2>&1; then
    echo "未找到 swiftc，请先安装 Command Line Tools：xcode-select --install"
    exit 1
fi

rm -rf "$APP" "$OLD_APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "==> 编译 Swift 源码"
SOURCES=()
while IFS= read -r f; do
    SOURCES+=("$f")
done < <(find "$ROOT/Sources" -name '*.swift' | sort)
swiftc -O -swift-version 5 "${SOURCES[@]}" -o "$APP/Contents/MacOS/InputSwitcher"

echo "==> 写入 Info.plist 与图标"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
if [ -f "$ROOT/Resources/AppIcon.icns" ]; then
    cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

echo "==> 签名"
if [ -f "$PASS_FILE" ] && [ -f "$SIGN_KEYCHAIN" ] && security find-identity -v -p codesigning 2>/dev/null | grep -q "$SIGN_ID"; then
    security unlock-keychain -p "$(cat "$PASS_FILE")" "$SIGN_KEYCHAIN" >/dev/null 2>&1 || true
    codesign --force --deep --sign "$SIGN_ID" --keychain "$SIGN_KEYCHAIN" "$APP" >/dev/null 2>&1
    echo "    使用自签名证书：${SIGN_ID}（签名身份固定，重新编译无需重新授权）"
else
    codesign --force --deep --sign - "$APP" >/dev/null 2>&1
    echo "    未找到自签名证书，回退 ad-hoc 签名（可运行 scripts/setup_signing.sh 初始化）"
fi
codesign --verify --deep --strict "$APP"

echo "构建完成：$APP"
echo "提示：启动后直接可用，无需辅助功能授权。"

if [ "${1:-}" = "--run" ]; then
    open "$APP"
fi
