#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="SwiftDBF"
APP_DIR="${APP_NAME}.app"
BIN=".build/release/${APP_NAME}"

echo "==> 编译 release 版本"
swift build -c release --disable-sandbox

echo "==> 组装 ${APP_DIR}"
rm -rf "${APP_DIR}"
mkdir -p "${APP_DIR}/Contents/MacOS" "${APP_DIR}/Contents/Resources"
cp "${BIN}" "${APP_DIR}/Contents/MacOS/${APP_NAME}"
cp "Info.plist" "${APP_DIR}/Contents/Info.plist"
cp "AppIcon.icns" "${APP_DIR}/Contents/Resources/AppIcon.icns"

echo "==> ad-hoc 签名"
codesign --force --deep --sign - "${APP_DIR}"

echo "==> 完成：${APP_DIR}"
