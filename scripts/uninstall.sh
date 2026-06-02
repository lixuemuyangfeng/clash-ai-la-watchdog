#!/bin/sh
set -eu

LABEL="com.codex.clash-ai-la-watchdog"
LAUNCH_AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"
USER_DOMAIN="gui/$(id -u)"

launchctl bootout "$USER_DOMAIN" "$LAUNCH_AGENT" >/dev/null 2>&1 || true
rm -f "$LAUNCH_AGENT"

echo "Uninstalled $LABEL"

