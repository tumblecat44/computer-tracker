# Activity Tracker

macOS 컴퓨터 사용 시간을 자동으로 기록하고 분석하는 로컬 트래커.

"체감상 비효율적" → "데이터로 증명" 할 수 있게 해줌.

## Features

- **자동 기록** — 백그라운드 데몬이 활성 앱, 브라우저 URL, 유휴 시간을 자동 수집
- **100% 로컬** — SQLite에 저장, 네트워크 전송 없음
- **브라우저 추적** — Chrome, Safari, Arc, Brave, Edge의 URL/탭 제목 수집
- **카테고리 분류** — 생산적 / 중립 / 비생산적 자동 분류 + 커스텀 규칙
- **CLI 리포트** — 일별/주별 사용 패턴 분석
- **경량** — 이벤트 기반 감지, CPU 거의 사용 안 함

## Requirements

- macOS 14+ (Sonoma)
- Swift 5.10+
- Xcode Command Line Tools

## Installation

```bash
git clone https://github.com/YOUR_USERNAME/activity-tracker.git
cd activity-tracker
./scripts/install.sh
```

설치 후:
1. **PATH 설정**: `echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc`
2. **접근성 권한**: 시스템 설정 > 개인정보 보호 및 보안 > 접근성에서 `tracker` 허용

## Usage

```bash
# 리포트
tracker report today           # 오늘 요약
tracker report yesterday       # 어제 요약
tracker report week            # 이번 주 요약
tracker report 2026-03-04      # 특정 날짜

# 카테고리 관리
tracker category list          # 현재 규칙 목록
tracker category add "twitch.tv" url_domain waste "트위치"
tracker category remove "twitch.tv"

# 실시간 모니터
tracker live                   # 현재 앱/URL 실시간 표시

# 데이터 내보내기
tracker export today --format csv
tracker export today --format json

# 상태 확인
tracker status
```

## Report Example

```
📊 2026-03-04 (화) 컴퓨터 사용 리포트
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
총 활성: 6h 20m  |  유휴: 1h 45m

🟢 생산적 (2h 35m, 41%)
  VS Code              1h 20m  ████████████
  github.com           0h 35m  ████
  Terminal             0h 40m  ██████

🟡 중립 (2h 10m, 34%)
  classroom.google.com 1h 30m  ██████████
  notion.so            0h 40m  █████

🔴 비생산적 (1h 35m, 25%)
  youtube.com          1h 05m  ███████
  discord.com          0h 30m  ███
```

## How It Works

| Data | Method | Latency |
|------|--------|---------|
| App switch | `NSWorkspace` notification | Instant |
| Browser URL | AppleScript (5s polling) | ~5s |
| Idle detection | IOKit `HIDIdleTime` | ~30s |

- **Deduplication**: 같은 앱 + URL + idle 상태면 중복 기록 안 함
- **Graceful degradation**: 접근성 권한 없으면 앱 이름만 수집

## Default Categories

25개 기본 규칙이 설치 시 자동 등록됨:

- **Productive**: VS Code, Xcode, Terminal, github.com, stackoverflow.com
- **Neutral**: Google Classroom, Notion, Slack, Gmail, ChatGPT, Claude
- **Waste**: YouTube, Discord, Reddit, Instagram, Twitter, namu.wiki

`tracker category add/remove`로 커스터마이징 가능.

## Data Storage

- **DB 위치**: `~/.activity-tracker/tracker.db`
- **로그**: `~/.activity-tracker/logs/`
- **포맷**: SQLite (GRDB + WAL mode)

데이터는 100% 로컬에 저장. 네트워크 전송 없음.

## Uninstall

```bash
./scripts/uninstall.sh
# 데이터도 삭제하려면:
rm -rf ~/.activity-tracker/
```

## Architecture

```
tracker daemon
    ├── AppTracker (NSWorkspace) → 앱 전환 이벤트
    ├── BrowserTracker (AppleScript) → URL 5초 폴링
    ├── IdleDetector (IOKit) → 유휴 감지
    └── ActivityStore → SQLite 저장 (중복 방지)

tracker report/category/live/export
    └── SQLite 읽기 전용 조회
```

## Tech Stack

- Swift 5.10 (Swift Package Manager)
- GRDB.swift 7.0 (SQLite)
- swift-argument-parser 1.3 (CLI)
- AppKit, IOKit (macOS frameworks)

## License

MIT
