#!/bin/bash
set -eu

source "$(dirname "$0")/utils.sh"

INFO_PLIST="${TARGET_BUILD_DIR}/${INFOPLIST_PATH}"
SHORT_VERSION=$(get_short_version)
BUNDLE_VERSION=$(get_bundle_version)
BUILD_VERSION=$(get_build_version)

# macOS 的短版本只使用三段数字，关于窗口和命令行显示完整版本。
plutil -replace MPDisplayVersion -string "$SHORT_VERSION" "$INFO_PLIST"
plutil -replace CFBundleShortVersionString -string "${SHORT_VERSION%%-*}" "$INFO_PLIST"
plutil -replace CFBundleVersion -string "$BUNDLE_VERSION" "$INFO_PLIST"
plutil -replace CFBundleBuildVersion -string "$BUILD_VERSION" "$INFO_PLIST"
