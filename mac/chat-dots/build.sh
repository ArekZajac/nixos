#!/bin/bash
# Builds Chat Dots, puts it in ~/Applications and starts it now and at each login.
# ./build.sh remove   takes it all away again
set -euo pipefail
cd "$(dirname "$0")"

name=uk.zajac.chat-dots
app="$HOME/Applications/Chat Dots.app"
agent="$HOME/Library/LaunchAgents/$name.plist"

launchctl bootout "gui/$(id -u)/$name" 2>/dev/null || true
if [ "${1:-}" = remove ]; then
  rm -rf "$app" "$agent"
  echo "Removed."
  exit
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc -O -swift-version 5 main.swift Dots.swift -o "$work/chat-dots"

mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$HOME/Library/LaunchAgents"
cp "$work/chat-dots" "$app/Contents/MacOS/chat-dots"
cp knock.mp3 "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Chat Dots</string>
  <key>CFBundleIdentifier</key><string>$name</string>
  <key>CFBundleExecutable</key><string>chat-dots</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.1</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"

cat > "$agent" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$name</string>
  <key>ProgramArguments</key><array><string>$app/Contents/MacOS/chat-dots</string></array>
  <key>RunAtLoad</key><true/>
  <key>LimitLoadToSessionType</key><string>Aqua</string>
</dict></plist>
PLIST
launchctl bootstrap "gui/$(id -u)" "$agent"
echo "Running. Dots appear while a chat on the server is busy."
