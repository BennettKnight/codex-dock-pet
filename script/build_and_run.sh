#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="CodexDockPet"
BUNDLE_ID="com.bennettknight.CodexDockPet"
MIN_SYSTEM_VERSION="13.0"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_RESOURCES="$APP_CONTENTS/Resources"
APP_BINARY="$APP_MACOS/$APP_NAME"
INFO_PLIST="$APP_CONTENTS/Info.plist"
BRAND_ICON_SOURCE="$ROOT_DIR/Assets/CodexDockPetMissingPetIcon.png"
ICONSET_DIR="$DIST_DIR/AppIcon.iconset"
APP_ICON="$APP_RESOURCES/AppIcon.icns"
APP_BRAND_ICON="$APP_RESOURCES/CodexDockPetIcon.png"
USER_APPLICATIONS_DIR="${HOME}/Applications"
INSTALLED_APP="$USER_APPLICATIONS_DIR/Codex Dock Pet.app"
INSTALL_STAGING="$USER_APPLICATIONS_DIR/.Codex Dock Pet.app.installing"
INSTALL_PREVIOUS="$USER_APPLICATIONS_DIR/.Codex Dock Pet.app.previous"

if [[ ! -f "$BRAND_ICON_SOURCE" ]]; then
  echo "missing app icon source: $BRAND_ICON_SOURCE" >&2
  exit 1
fi

swift build --package-path "$ROOT_DIR"
BUILD_BINARY="$(swift build --package-path "$ROOT_DIR" --show-bin-path)/$APP_NAME"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_MACOS" "$APP_RESOURCES"
cp "$BUILD_BINARY" "$APP_BINARY"
chmod +x "$APP_BINARY"

rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"
/usr/bin/sips -z 16 16 "$BRAND_ICON_SOURCE" --out "$ICONSET_DIR/icon_16x16.png" >/dev/null
/usr/bin/sips -z 32 32 "$BRAND_ICON_SOURCE" --out "$ICONSET_DIR/icon_16x16@2x.png" >/dev/null
/usr/bin/sips -z 32 32 "$BRAND_ICON_SOURCE" --out "$ICONSET_DIR/icon_32x32.png" >/dev/null
/usr/bin/sips -z 64 64 "$BRAND_ICON_SOURCE" --out "$ICONSET_DIR/icon_32x32@2x.png" >/dev/null
/usr/bin/sips -z 128 128 "$BRAND_ICON_SOURCE" --out "$ICONSET_DIR/icon_128x128.png" >/dev/null
/usr/bin/sips -z 256 256 "$BRAND_ICON_SOURCE" --out "$ICONSET_DIR/icon_128x128@2x.png" >/dev/null
/usr/bin/sips -z 256 256 "$BRAND_ICON_SOURCE" --out "$ICONSET_DIR/icon_256x256.png" >/dev/null
/usr/bin/sips -z 512 512 "$BRAND_ICON_SOURCE" --out "$ICONSET_DIR/icon_256x256@2x.png" >/dev/null
/usr/bin/sips -z 512 512 "$BRAND_ICON_SOURCE" --out "$ICONSET_DIR/icon_512x512.png" >/dev/null
/usr/bin/sips -z 1024 1024 "$BRAND_ICON_SOURCE" --out "$ICONSET_DIR/icon_512x512@2x.png" >/dev/null
/usr/bin/iconutil --convert icns --output "$APP_ICON" "$ICONSET_DIR"
cp "$BRAND_ICON_SOURCE" "$APP_BRAND_ICON"

cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>Codex Dock Pet</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.2.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_SYSTEM_VERSION</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

/usr/bin/codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null

open_app() {
  /usr/bin/open -n "$APP_BUNDLE"
}

stop_running_app() {
  pkill -x "$APP_NAME" >/dev/null 2>&1 || true
}

verify_bundle() {
  local bundle="$1"
  local plist="$bundle/Contents/Info.plist"
  local binary="$bundle/Contents/MacOS/$APP_NAME"
  local declared_minimum

  /usr/bin/plutil -lint "$plist" >/dev/null
  /usr/bin/codesign --verify --deep --strict "$bundle"
  [[ -x "$binary" ]]
  /usr/bin/lipo -archs "$binary" >/dev/null
  declared_minimum="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$plist")"
  [[ "$declared_minimum" == "$MIN_SYSTEM_VERSION" ]]
}

install_app() {
  mkdir -p "$USER_APPLICATIONS_DIR"
  rm -rf "$INSTALL_STAGING" "$INSTALL_PREVIOUS"
  /usr/bin/ditto "$APP_BUNDLE" "$INSTALL_STAGING"
  verify_bundle "$INSTALL_STAGING"

  if [[ -e "$INSTALLED_APP" ]]; then
    /bin/mv "$INSTALLED_APP" "$INSTALL_PREVIOUS"
  fi
  if /bin/mv "$INSTALL_STAGING" "$INSTALLED_APP"; then
    rm -rf "$INSTALL_PREVIOUS"
  else
    if [[ -e "$INSTALL_PREVIOUS" ]]; then
      /bin/mv "$INSTALL_PREVIOUS" "$INSTALLED_APP"
    fi
    return 1
  fi

  verify_bundle "$INSTALLED_APP"
}

case "$MODE" in
  --build|build)
    ;;
  run)
    stop_running_app
    open_app
    ;;
  --debug|debug)
    stop_running_app
    lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    stop_running_app
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --status-logs|status-logs)
    stop_running_app
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    swift test --package-path "$ROOT_DIR"
    verify_bundle "$APP_BUNDLE"
    stop_running_app
    open_app
    sleep 2
    pgrep -x "$APP_NAME" >/dev/null
    echo "verified tests, bundle metadata, signature, architecture, and launch"
    ;;
  --install|install)
    stop_running_app
    install_app
    /usr/bin/open -n "$INSTALLED_APP"
    ;;
  *)
    echo "usage: $0 [run|--build|--debug|--logs|--status-logs|--verify|--install]" >&2
    exit 2
    ;;
esac
