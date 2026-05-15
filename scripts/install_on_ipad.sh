#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT="$ROOT_DIR/PianoCars.xcodeproj"
SCHEME="PianoCars"
DERIVED_DATA="$ROOT_DIR/build/DerivedData"
DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export DEVELOPER_DIR

DEVICE_ID="${1:-}"

if [[ -z "$DEVICE_ID" ]]; then
  DEVICE_ID="$(
    xcodebuild -project "$PROJECT" -scheme "$SCHEME" -showdestinations 2>/dev/null |
      sed -nE 's/.*platform:iOS,.*id:([^,]+), name:.*/\1/p' |
      grep -v placeholder |
      head -n 1
  )"
fi

if [[ -z "$DEVICE_ID" ]]; then
  echo "No connected iPad/iPhone destination found."
  echo "Connect the iPad, unlock it, and trust this Mac, then run this script again."
  exit 1
fi

INSTALL_DATE="$(date '+%Y-%m-%d %H:%M:%S %Z')"
APP_PATH="$DERIVED_DATA/Build/Products/Debug-iphoneos/PianoCars.app"
BUILD_INFO_FILE="$ROOT_DIR/PianoCars/GeneratedBuildInfo.swift"
ORIGINAL_BUILD_INFO="$(cat "$BUILD_INFO_FILE")"

restore_build_info() {
  printf '%s\n' "$ORIGINAL_BUILD_INFO" > "$BUILD_INFO_FILE"
}

trap restore_build_info EXIT

echo "Building for device: $DEVICE_ID"
echo "Stamping install date: $INSTALL_DATE"

printf 'enum GeneratedBuildInfo {\n    static let installDate = "%s"\n}\n' "$INSTALL_DATE" > "$BUILD_INFO_FILE"

xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -destination "platform=iOS,id=$DEVICE_ID" \
  -configuration Debug \
  -derivedDataPath "$DERIVED_DATA" \
  -allowProvisioningUpdates \
  build

echo "Installing app..."
xcrun devicectl device install app --device "$DEVICE_ID" "$APP_PATH"

echo "Installed PianoCars with timestamp: $INSTALL_DATE"
