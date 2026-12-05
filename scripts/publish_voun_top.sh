#!/usr/bin/env bash
# 一键编译 Android APK + iOS 无签名 IPA（巨魔 TrollStore / 自签通用），
# 自动清理服务器旧安装包并发布到腾讯云 https://voun.top/jinhuan/
#
# 用法：
#   1. 先在 pubspec.yaml 递增版本号，例如 version: 0.2.14+16
#   2. 执行：
#      ./scripts/publish_voun_top.sh "1. 优化体验\n2. 修复问题"
#   可选环境变量：
#      FORCE_UPDATE=true MIN_BUILD=12 SKIP_IOS=1 ./scripts/publish_voun_top.sh "更新说明"

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

SSH_HOST="${SSH_HOST:-ldc-watch}"
REMOTE_DIR="/opt/1panel/apps/openresty/openresty/www/sites/voun.top/index/jinhuan"
PUBLIC_BASE="https://voun.top/jinhuan"

if [[ -d "/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home" ]]; then
  export JAVA_HOME="/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home"
  export PATH="$JAVA_HOME/bin:$PATH"
fi

RAW_VER="$(grep -E '^version:[[:space:]]*' pubspec.yaml | head -n1 | awk '{print $2}')"
VERSION_NAME="${RAW_VER%%+*}"
BUILD_NUMBER="${RAW_VER#*+}"
if [[ "$BUILD_NUMBER" == "$RAW_VER" ]]; then
  BUILD_NUMBER="1"
fi

CHANGELOG_TEXT="${1:-常规体验优化与问题修复}"
FORCE_FLAG="${FORCE_UPDATE:-false}"
MIN_BUILD="${MIN_BUILD:-1}"
TODAY="$(date +%Y-%m-%d)"

APK_NAME="jinhuan-${VERSION_NAME}-${BUILD_NUMBER}.apk"
IPA_NAME="jinhuan-${VERSION_NAME}-${BUILD_NUMBER}.ipa"
STAGE_DIR="$ROOT_DIR/build/release_publish"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR"

echo "==> [1/4] 编译 Android Release APK (v${VERSION_NAME}+${BUILD_NUMBER})..."
flutter build apk --release
cp "$ROOT_DIR/build/app/outputs/flutter-apk/app-release.apk" "$STAGE_DIR/$APK_NAME"

HAS_IPA="0"
if [[ "${SKIP_IOS:-0}" != "1" ]]; then
  echo "==> [2/4] 编译 iOS 无签名 IPA（适配巨魔 TrollStore / 自签工具）..."
  flutter build ios --release --no-codesign
  mkdir -p "$STAGE_DIR/Payload"
  cp -R "$ROOT_DIR/build/ios/iphoneos/Runner.app" "$STAGE_DIR/Payload/Runner.app"
  (cd "$STAGE_DIR" && zip -qry "$IPA_NAME" Payload)
  rm -rf "$STAGE_DIR/Payload"
  HAS_IPA="1"
else
  echo "==> [2/4] 已跳过 iOS IPA 编译 (SKIP_IOS=1)"
fi

echo "==> [3/4] 生成 version.json..."
python3 - "$VERSION_NAME" "$BUILD_NUMBER" "$MIN_BUILD" "$FORCE_FLAG" "$CHANGELOG_TEXT" "$TODAY" "$PUBLIC_BASE/$APK_NAME" "$PUBLIC_BASE/$IPA_NAME" "$HAS_IPA" "$STAGE_DIR/version.json" << 'PY'
import json, sys

ver, build, min_b, force_s, notes_raw, today, apk_url, ipa_url, has_ipa, out_path = sys.argv[1:]
lines = [ln.strip() for ln in notes_raw.replace("\\n", "\n").splitlines() if ln.strip()]
manifest = {
    "latest_version": ver,
    "build_number": int(build),
    "min_supported_build": int(min_b),
    "force": force_s.lower() in ("1", "true", "yes"),
    "title": f"发现新版本 v{ver}",
    "changelog": lines or ["常规体验优化与问题修复"],
    "android_apk_url": apk_url,
    "published_at": today,
}
if has_ipa == "1":
    manifest["ios_ipa_url"] = ipa_url

with open(out_path, "w", encoding="utf-8") as f:
    json.dump(manifest, f, ensure_ascii=False, indent=2)
    f.write("\n")
PY

echo "==> [4/4] 清理腾讯云旧安装包并上传至 ${SSH_HOST}:${REMOTE_DIR}..."
ssh "$SSH_HOST" "mkdir -p '$REMOTE_DIR' && rm -f '$REMOTE_DIR'/jinhuan-*.apk '$REMOTE_DIR'/jinhuan-*.ipa"
if [[ "$HAS_IPA" == "1" ]]; then
  scp "$STAGE_DIR/$APK_NAME" "$STAGE_DIR/$IPA_NAME" "$STAGE_DIR/version.json" "${SSH_HOST}:${REMOTE_DIR}/"
else
  scp "$STAGE_DIR/$APK_NAME" "$STAGE_DIR/version.json" "${SSH_HOST}:${REMOTE_DIR}/"
fi

echo ""
echo "✅ 发布完成！"
echo "   更新检测地址: ${PUBLIC_BASE}/version.json"
echo "   Android APK : ${PUBLIC_BASE}/${APK_NAME}"
if [[ "$HAS_IPA" == "1" ]]; then
  echo "   iOS IPA     : ${PUBLIC_BASE}/${IPA_NAME}"
fi
