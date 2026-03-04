#!/bin/bash
set -e
cd "$(dirname "$0")/.."

INSTALL_DIR="$HOME/.local/bin"
PLIST_NAME="com.activity-tracker.plist"
LOG_DIR="$HOME/.activity-tracker/logs"

echo "🔨 Building ActivityTracker..."
swift build -c release

echo "📦 Installing binary..."
mkdir -p "$INSTALL_DIR"
cp .build/release/tracker "$INSTALL_DIR/tracker"

echo "📁 Creating log directory..."
mkdir -p "$LOG_DIR"

echo "⚙️  Generating LaunchAgent..."
TRACKER_PATH="$INSTALL_DIR/tracker"
sed -e "s|__TRACKER_PATH__|${TRACKER_PATH}|g" \
    -e "s|__LOG_DIR__|${LOG_DIR}|g" \
    Resources/com.activity-tracker.plist.template \
    > "$HOME/Library/LaunchAgents/$PLIST_NAME"

echo "🚀 Loading LaunchAgent..."
launchctl load "$HOME/Library/LaunchAgents/$PLIST_NAME" 2>/dev/null || true

echo ""
echo "✅ 설치 완료!"
echo ""
echo "📌 다음 단계:"
echo "   1. PATH에 $INSTALL_DIR 추가 (없으면):"
echo "      echo 'export PATH=\"\$HOME/.local/bin:\$PATH\"' >> ~/.zshrc"
echo "   2. 시스템 설정 > 개인정보 보호 및 보안 > 접근성에서 'tracker' 허용"
echo "   3. tracker status 로 상태 확인"
echo "   4. tracker report today 로 오늘 리포트 확인"
