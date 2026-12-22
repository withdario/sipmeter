#!/bin/sh
# Builds Sipmeter.app from source and installs it for the current user.
#   ./install.sh               build, install to ~/Applications, start now and at every login
#   ./install.sh --no-login    same, without starting at login
#   ./install.sh --build-only  only build .build/Sipmeter.app
#   ./install.sh --uninstall   stop and remove the app and the login item
set -eu
cd "$(dirname "$0")"
ID=io.github.withdario.sipmeter
DEST="$HOME/Applications/Sipmeter.app"
AGENT="$HOME/Library/LaunchAgents/$ID.plist"
APP=.build/Sipmeter.app

if [ "${1:-}" = "--uninstall" ]; then
  pkill -x Sipmeter 2>/dev/null || true
  rm -rf "$DEST" "$AGENT"
  echo "Sipmeter removed. Your own keys, if any, stay in ~/.config/sipmeter."
  exit 0
fi

command -v swift >/dev/null || { echo "Swift is missing. Run: xcode-select --install"; exit 1; }
swift build -c release
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/Sipmeter" "$APP/Contents/MacOS/Sipmeter"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Sipmeter</string>
  <key>CFBundleIdentifier</key><string>$ID</string>
  <key>CFBundleExecutable</key><string>Sipmeter</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0.0</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
[ "${1:-}" = "--build-only" ] && { echo "Built $APP"; exit 0; }

pkill -x Sipmeter 2>/dev/null || true
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
ditto "$APP" "$DEST"
if [ "${1:-}" != "--no-login" ]; then
  mkdir -p "$HOME/Library/LaunchAgents"
  cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$ID</string>
  <key>ProgramArguments</key><array><string>/usr/bin/open</string><string>-a</string><string>$DEST</string></array>
  <key>RunAtLoad</key><true/>
</dict></plist>
PLIST
fi
open "$DEST"
echo "Sipmeter is running: look for the gauge icon in the menu bar."
