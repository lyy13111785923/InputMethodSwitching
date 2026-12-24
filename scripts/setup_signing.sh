#!/bin/bash
# 一次性初始化本地自签名代码签名证书（写入独立钥匙串，不依赖 Apple 开发者账号）
# 生成后 build.sh 会自动使用该证书签名，签名身份跨重新编译保持不变。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SIGN_ID="InputSwitcher Local Signer"
KEYCHAIN="$HOME/Library/Keychains/InputSwitcherSigning.keychain-db"
PASS_FILE="$ROOT/scripts/signing-keychain.pass"
TMP="$(mktemp -d /tmp/inputswitcher-signing.XXXXXX)"

if [ -f "$PASS_FILE" ] && [ -f "$KEYCHAIN" ] && security find-identity -v -p codesigning 2>/dev/null | grep -q "$SIGN_ID"; then
    echo "签名证书已存在：$SIGN_ID"
    exit 0
fi

PASS="$(openssl rand -hex 16)"
printf '%s' "$PASS" > "$PASS_FILE"
chmod 600 "$PASS_FILE"

security delete-keychain "$KEYCHAIN" 2>/dev/null || true
security create-keychain -p "$PASS" "$KEYCHAIN"
security set-keychain-settings -lut 21600 "$KEYCHAIN"
security unlock-keychain -p "$PASS" "$KEYCHAIN"

cd "$TMP"
openssl req -x509 -newkey rsa:2048 -sha256 -keyout key.pem -out cert.pem -days 3650 -nodes \
    -subj "/CN=$SIGN_ID/O=Local" \
    -addext "basicConstraints=critical,CA:false" \
    -addext "keyUsage=critical,digitalSignature" \
    -addext "extendedKeyUsage=critical,codeSigning" 2>/dev/null

# 注意：OpenSSL 3 的 p12 默认加密与 macOS security import 不兼容，这里分别导入证书与私钥
security import cert.pem -k "$KEYCHAIN"
security import key.pem -k "$KEYCHAIN" -T /usr/bin/codesign -T /usr/bin/security -A
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$PASS" "$KEYCHAIN" >/dev/null

security list-keychains -d user -s "$KEYCHAIN" "$HOME/Library/Keychains/login.keychain-db"
security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" cert.pem
rm -rf "$TMP"

echo "已创建签名证书：$SIGN_ID"
echo "钥匙串：$KEYCHAIN"
echo "密码保存在：$PASS_FILE（已设置 600 权限，仅本机可用）"
security find-identity -v -p codesigning
