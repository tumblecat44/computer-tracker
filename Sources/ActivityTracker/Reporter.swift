import Foundation

final class Reporter {
    private let db: Database
    private let categoryEngine: CategoryEngine

    init(db: Database) throws {
        self.db = db
        self.categoryEngine = try CategoryEngine(db: db)
    }

    // MARK: - Session Building

    struct Session {
        let appName: String
        let bundleID: String
        let browserDomain: String?
        let startTime: Date
        var endTime: Date
        let category: CategoryRule.Category
        let label: String?
        let isIdle: Bool

        var duration: TimeInterval { endTime.timeIntervalSince(startTime) }
        var displayName: String { browserDomain ?? label ?? appName }
    }

    func buildSessions(from records: [ActivityRecord]) -> [Session] {
        guard !records.isEmpty else { return [] }

        var sessions: [Session] = []
        var current: Session?

        for record in records {
            let domain = record.browserURL.flatMap { extractDomain(from: $0) }
            let cat = categoryEngine.categorize(record)
            let lbl = categoryEngine.label(for: record)

            let isSame = current.map { s in
                s.appName == record.appName
                    && s.browserDomain == domain
                    && s.isIdle == record.isIdle
            } ?? false

            if isSame, let prev = current {
                // Extend current session (only if gap < 30s)
                if record.timestamp.timeIntervalSince(prev.endTime) < 30 {
                    current?.endTime = record.timestamp
                } else {
                    sessions.append(prev)
                    current = Session(
                        appName: record.appName, bundleID: record.bundleID,
                        browserDomain: domain, startTime: record.timestamp,
                        endTime: record.timestamp, category: cat,
                        label: lbl, isIdle: record.isIdle
                    )
                }
            } else {
                if let prev = current { sessions.append(prev) }
                current = Session(
                    appName: record.appName, bundleID: record.bundleID,
                    browserDomain: domain, startTime: record.timestamp,
                    endTime: record.timestamp, category: cat,
                    label: lbl, isIdle: record.isIdle
                )
            }
        }
        if let last = current { sessions.append(last) }

        // Add 5 seconds to the last session's end time to account for poll interval
        if var lastSession = sessions.last {
            lastSession.endTime = lastSession.endTime.addingTimeInterval(5)
            sessions[sessions.count - 1] = lastSession
        }

        return sessions
    }

    // MARK: - Report

    struct DayReport {
        let date: Date
        let totalActive: TimeInterval
        let totalIdle: TimeInterval
        let byCategory: [(CategoryRule.Category, TimeInterval)]
        let topItems: [(name: String, duration: TimeInterval, category: CategoryRule.Category)]
        let hourlyBreakdown: [Int: CategoryRule.Category]  // hour → dominant category
    }

    func reportDay(_ date: Date) throws -> DayReport {
        let records = try db.activities(for: date)
        let sessions = buildSessions(from: records)

        let activeSessions = sessions.filter { !$0.isIdle }
        let idleSessions = sessions.filter { $0.isIdle }

        let totalActive = activeSessions.reduce(0.0) { $0 + $1.duration }
        let totalIdle = idleSessions.reduce(0.0) { $0 + $1.duration }

        // Group by category
        var catTotals: [CategoryRule.Category: TimeInterval] = [:]
        for s in activeSessions {
            catTotals[s.category, default: 0] += s.duration
        }
        let byCategory = catTotals.sorted { $0.value > $1.value }

        // Group by display name
        var nameTotals: [String: (duration: TimeInterval, category: CategoryRule.Category)] = [:]
        for s in activeSessions {
            let key = s.displayName
            let existing = nameTotals[key]
            nameTotals[key] = (
                duration: (existing?.duration ?? 0) + s.duration,
                category: existing?.category ?? s.category
            )
        }
        let topItems = nameTotals
            .map { (name: $0.key, duration: $0.value.duration, category: $0.value.category) }
            .sorted { $0.duration > $1.duration }

        // Hourly breakdown
        var hourlyMap: [Int: [CategoryRule.Category: TimeInterval]] = [:]
        let calendar = Calendar.current
        for s in activeSessions {
            let hour = calendar.component(.hour, from: s.startTime)
            hourlyMap[hour, default: [:]][s.category, default: 0] += s.duration
        }
        var hourly: [Int: CategoryRule.Category] = [:]
        for (hour, cats) in hourlyMap {
            hourly[hour] = cats.max(by: { $0.value < $1.value })?.key ?? .uncategorized
        }

        return DayReport(
            date: date,
            totalActive: totalActive,
            totalIdle: totalIdle,
            byCategory: byCategory,
            topItems: topItems,
            hourlyBreakdown: hourly
        )
    }

    // MARK: - Print

    func printDayReport(_ report: DayReport) {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd (E)"
        df.locale = Locale(identifier: "ko_KR")

        print()
        print("📊 \(df.string(from: report.date)) 컴퓨터 사용 리포트")
        print("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
        print("총 활성: \(formatDuration(report.totalActive))  |  유휴: \(formatDuration(report.totalIdle))")
        print()

        let categoryOrder: [CategoryRule.Category] = [.productive, .neutral, .waste, .uncategorized]
        let icons: [CategoryRule.Category: String] = [
            .productive: "🟢", .neutral: "🟡", .waste: "🔴", .uncategorized: "⚪"
        ]
        let names: [CategoryRule.Category: String] = [
            .productive: "생산적", .neutral: "중립", .waste: "비생산적", .uncategorized: "미분류"
        ]

        let maxBarWidth = 20.0

        for cat in categoryOrder {
            guard let total = report.byCategory.first(where: { $0.0 == cat })?.1, total > 0 else {
                continue
            }
            let pct = report.totalActive > 0 ? Int(total / report.totalActive * 100) : 0
            let icon = icons[cat] ?? "⚪"
            let name = names[cat] ?? "기타"

            print("\(icon) \(name) (\(formatDuration(total)), \(pct)%)")

            let items = report.topItems.filter { $0.category == cat }
            for item in items.prefix(5) {
                let barLen = report.totalActive > 0
                    ? Int(item.duration / report.totalActive * maxBarWidth)
                    : 0
                let bar = String(repeating: "█", count: max(1, barLen))
                print("  \(pad(item.name, to: 22)) \(formatDuration(item.duration))  \(bar)")
            }
            print()
        }

        // Hourly
        if !report.hourlyBreakdown.isEmpty {
            print("⏰ 시간대별")
            let hours = report.hourlyBreakdown.keys.sorted()
            for h in hours {
                let cat = report.hourlyBreakdown[h] ?? .uncategorized
                let icon = icons[cat] ?? "⚪"
                print("  \(String(format: "%02d", h))시 \(icon)")
            }
            print()
        }
    }

    // MARK: - Helpers

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let h = Int(seconds) / 3600
        let m = (Int(seconds) % 3600) / 60
        if h > 0 {
            return "\(h)h \(String(format: "%02d", m))m"
        }
        return "\(m)m"
    }

    private func pad(_ s: String, to length: Int) -> String {
        if s.count >= length { return String(s.prefix(length)) }
        return s + String(repeating: " ", count: length - s.count)
    }
}
