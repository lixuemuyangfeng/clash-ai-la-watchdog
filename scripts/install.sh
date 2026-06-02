#!/bin/sh
set -eu

LABEL="com.codex.clash-ai-la-watchdog"
APP_DIR="$HOME/Library/Application Support/io.github.clash-verge-rev.clash-verge-rev"
INSTALL_DIR="$APP_DIR/codex-watchdog"
SCRIPT_PATH="$INSTALL_DIR/clash_ai_la_watchdog.rb"
LAUNCH_AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"
USER_DOMAIN="gui/$(id -u)"

ROOT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"

mkdir -p "$INSTALL_DIR" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
cp "$ROOT_DIR/bin/clash-ai-la-watchdog.rb" "$SCRIPT_PATH"
chmod 0644 "$SCRIPT_PATH"

cat > "$LAUNCH_AGENT" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$LABEL</string>

  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/ruby</string>
    <string>$SCRIPT_PATH</string>
  </array>

  <key>RunAtLoad</key>
  <true/>

  <key>StartInterval</key>
  <integer>10</integer>

  <key>StandardOutPath</key>
  <string>$HOME/Library/Logs/$LABEL.stdout.log</string>

  <key>StandardErrorPath</key>
  <string>$HOME/Library/Logs/$LABEL.stderr.log</string>
</dict>
</plist>
EOF

launchctl bootout "$USER_DOMAIN" "$LAUNCH_AGENT" >/dev/null 2>&1 || true
launchctl bootstrap "$USER_DOMAIN" "$LAUNCH_AGENT"
ruby "$SCRIPT_PATH" --force
launchctl kickstart -k "$USER_DOMAIN/$LABEL" >/dev/null 2>&1 || true

echo "Installed $LABEL"
echo "LaunchAgent: $LAUNCH_AGENT"
echo "Watchdog: $SCRIPT_PATH"

