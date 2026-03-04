#!/bin/bash
set -e

PLIST_NAME="com.activity-tracker.plist"

echo "⏹  Stopping ActivityTracker..."
launchctl unload "$HOME/Library/LaunchAgents/$PLIST_NAME" 2>/dev/null || true

echo "🗑  Removing files..."
rm -f "$HOME/.local/bin/tracker"
rm -f "$HOME/Library/LaunchAgents/$PLIST_NAME"

echo ""
echo "✅ 제거 완료!"
echo "   데이터는 보존됨: ~/.activity-tracker/"
echo "   데이터도 삭제하려면: rm -rf ~/.activity-tracker/"
