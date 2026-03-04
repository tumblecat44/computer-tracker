import AppKit
import ArgumentParser
import Foundation

let defaultDBPath = NSHomeDirectory() + "/.activity-tracker/tracker.db"

// MARK: - Root Command

struct Tracker: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "tracker",
        abstract: "macOS Activity Tracker — 컴퓨터 사용 시간 자동 기록",
        subcommands: [Daemon.self, Report.self, Category.self, Live.self, Export.self, Status.self]
    )
}

// MARK: - Daemon

struct Daemon: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "백그라운드 데몬 시작 (활동 기록)"
    )

    func run() throws {
        print("🚀 Activity Tracker 데몬 시작")
        print("   DB: \(defaultDBPath)")

        // Check accessibility permission for window title tracking
        let axTrusted = AXIsProcessTrusted()
        if axTrusted {
            print("   접근성 권한: ✅ (윈도우 타이틀 수집 활성)")
        } else {
            print("   접근성 권한: ❌ (앱 이름만 수집)")
            print("   → 시스템 설정 > 개인정보 보호 및 보안 > 접근성에서 허용")
        }

        let db = try Database(path: defaultDBPath)
        let store = ActivityStore(db: db)
        store.start()

        print("   Ctrl+C로 종료")
        print()

        // Keep alive with NSApplication run loop (required for NSWorkspace)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)  // No dock icon
        app.run()
    }
}

// MARK: - Report

struct Report: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "사용 리포트 출력"
    )

    @Argument(help: "today, yesterday, week, 또는 YYYY-MM-DD")
    var period: String = "today"

    func run() throws {
        let db = try Database(path: defaultDBPath)
        let reporter = try Reporter(db: db)

        let calendar = Calendar.current
        let date: Date

        switch period {
        case "today":
            date = Date()
        case "yesterday":
            date = calendar.date(byAdding: .day, value: -1, to: Date())!
        case "week":
            // Print last 7 days
            for i in (0..<7).reversed() {
                let d = calendar.date(byAdding: .day, value: -i, to: Date())!
                let report = try reporter.reportDay(d)
                if report.totalActive > 0 {
                    reporter.printDayReport(report)
                }
            }
            return
        default:
            let df = DateFormatter()
            df.dateFormat = "yyyy-MM-dd"
            guard let parsed = df.date(from: period) else {
                print("❌ 날짜 형식 오류: \(period) (YYYY-MM-DD 형식 사용)")
                return
            }
            date = parsed
        }

        let report = try reporter.reportDay(date)
        if report.totalActive > 0 {
            reporter.printDayReport(report)
        } else {
            let df = DateFormatter()
            df.dateFormat = "yyyy-MM-dd"
            print("📭 \(df.string(from: date)) 기록이 없습니다.")
        }
    }
}

// MARK: - Category

struct Category: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "카테고리 규칙 관리",
        subcommands: [CategoryList.self, CategoryAdd.self, CategoryRemove.self]
    )
}

struct CategoryList: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "카테고리 규칙 목록"
    )

    func run() throws {
        let db = try Database(path: defaultDBPath)
        let categories = try db.categories()

        let icons: [CategoryRule.Category: String] = [
            .productive: "🟢", .neutral: "🟡", .waste: "🔴", .uncategorized: "⚪",
        ]

        print()
        print("📋 카테고리 규칙 (\(categories.count)개)")
        print("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")

        for cat in [CategoryRule.Category.productive, .neutral, .waste] {
            let rules = categories.filter { $0.category == cat }
            if rules.isEmpty { continue }
            let icon = icons[cat] ?? "⚪"
            print("\n\(icon) \(cat.rawValue)")
            for r in rules {
                print("  \(r.pattern) (\(r.matchType.rawValue)) → \(r.label ?? "")")
            }
        }
        print()
    }
}

struct CategoryAdd: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "add",
        abstract: "카테고리 규칙 추가"
    )

    @Argument(help: "패턴 (예: youtube.com, com.apple.Terminal)")
    var pattern: String

    @Argument(help: "매칭 타입: bundle_id, url_domain, app_name")
    var matchType: String

    @Argument(help: "카테고리: productive, neutral, waste")
    var category: String

    @Argument(help: "라벨 (한글 이름)")
    var label: String?

    func run() throws {
        guard let mt = CategoryRule.MatchType(rawValue: matchType) else {
            print("❌ 잘못된 매칭 타입: \(matchType)")
            return
        }
        guard let cat = CategoryRule.Category(rawValue: category) else {
            print("❌ 잘못된 카테고리: \(category)")
            return
        }
        let db = try Database(path: defaultDBPath)
        try db.insertCategory(CategoryRule(pattern: pattern, matchType: mt, category: cat, label: label))
        print("✅ 추가됨: \(pattern) → \(category)")
    }
}

struct CategoryRemove: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "remove",
        abstract: "카테고리 규칙 삭제"
    )

    @Argument(help: "삭제할 패턴")
    var pattern: String

    func run() throws {
        let db = try Database(path: defaultDBPath)
        try db.deleteCategory(pattern: pattern)
        print("✅ 삭제됨: \(pattern)")
    }
}

// MARK: - Live

struct Live: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "실시간 활동 모니터"
    )

    func run() throws {
        print("👁 실시간 모니터 (Ctrl+C로 종료)")
        print("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")

        let browserTracker = BrowserTracker()
        let idleDetector = IdleDetector()

        while true {
            if let app = NSWorkspace.shared.frontmostApplication,
               app.activationPolicy == .regular
            {
                let name = app.localizedName ?? "Unknown"
                let bundleID = app.bundleIdentifier ?? ""
                let idle = idleDetector.currentIdleTime()
                let idleStr = idle > 5 ? " (idle \(Int(idle))s)" : ""

                var line = "\r\(name)"
                if browserTracker.isBrowser(bundleID),
                   let tab = browserTracker.fetchCurrentTab(bundleID: bundleID)
                {
                    line += " → \(tab.domain)"
                }
                line += idleStr

                // Clear line and print
                print("\r\(String(repeating: " ", count: 80))", terminator: "")
                print(line, terminator: "")
                fflush(stdout)
            }
            Thread.sleep(forTimeInterval: 2)
        }
    }
}

// MARK: - Export

struct Export: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "데이터 내보내기 (CSV/JSON)"
    )

    @Argument(help: "날짜 (YYYY-MM-DD) 또는 today")
    var period: String = "today"

    @Option(name: .long, help: "출력 형식: csv, json")
    var format: String = "json"

    func run() throws {
        let db = try Database(path: defaultDBPath)
        let calendar = Calendar.current

        let date: Date
        switch period {
        case "today": date = Date()
        case "yesterday": date = calendar.date(byAdding: .day, value: -1, to: Date())!
        default:
            let df = DateFormatter()
            df.dateFormat = "yyyy-MM-dd"
            guard let parsed = df.date(from: period) else {
                print("❌ 날짜 형식 오류")
                return
            }
            date = parsed
        }

        let records = try db.activities(for: date)
        let df = ISO8601DateFormatter()

        switch format {
        case "csv":
            print("timestamp,app_name,bundle_id,browser_url,browser_title,idle_seconds,is_idle")
            for r in records {
                let ts = df.string(from: r.timestamp)
                print(
                    "\(ts),\(csvEscape(r.appName)),\(csvEscape(r.bundleID)),\(csvEscape(r.browserURL ?? "")),\(csvEscape(r.browserTitle ?? "")),\(r.idleSeconds),\(r.isIdle)"
                )
            }
        default:
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(records)
            print(String(data: data, encoding: .utf8) ?? "[]")
        }
    }
}

// MARK: - Status

struct Status: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "데몬 상태 및 DB 정보"
    )

    func run() throws {
        let db = try Database(path: defaultDBPath)
        let count = try db.recordCount()
        let todayCount = try db.activities(for: Date()).count
        let catCount = try db.categories().count

        let fileSize = (try? FileManager.default.attributesOfItem(atPath: defaultDBPath)[.size] as? Int64) ?? 0

        print()
        print("📊 Activity Tracker 상태")
        print("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
        print("  DB 경로:    \(defaultDBPath)")
        print("  DB 크기:    \(formatBytes(fileSize))")
        print("  총 레코드:  \(count)")
        print("  오늘 레코드: \(todayCount)")
        print("  카테고리:   \(catCount)개 규칙")
        print()
    }

    private func formatBytes(_ bytes: Int64) -> String {
        if bytes < 1024 { return "\(bytes) B" }
        if bytes < 1024 * 1024 { return "\(bytes / 1024) KB" }
        return String(format: "%.1f MB", Double(bytes) / 1024 / 1024)
    }
}

// MARK: - Helpers

private func csvEscape(_ value: String) -> String {
    if value.contains(",") || value.contains("\"") || value.contains("\n")
        || value.hasPrefix("=") || value.hasPrefix("+")
        || value.hasPrefix("-") || value.hasPrefix("@")
    {
        return "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
    }
    return value
}

// MARK: - Entry Point

Tracker.main()
