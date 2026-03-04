import Foundation
import GRDB

final class Database {
    let dbQueue: DatabaseQueue

    init(path: String) throws {
        // Ensure directory exists
        let dir = (path as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

        dbQueue = try DatabaseQueue(path: path)
        try migrate()
        try seedDefaultCategories()
    }

    // MARK: - Migration

    private func migrate() throws {
        var migrator = DatabaseMigrator()

        migrator.registerMigration("v1") { db in
            try db.create(table: "activities", ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("timestamp", .datetime).notNull().indexed()
                t.column("appName", .text).notNull()
                t.column("bundleID", .text).notNull()
                t.column("windowTitle", .text)
                t.column("browserURL", .text)
                t.column("browserTitle", .text)
                t.column("idleSeconds", .double).notNull().defaults(to: 0)
                t.column("isIdle", .boolean).notNull().defaults(to: false)
            }

            try db.create(table: "categories", ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("pattern", .text).notNull().unique()
                t.column("matchType", .text).notNull()
                t.column("category", .text).notNull()
                t.column("label", .text)
            }

            try db.create(
                index: "idx_activities_app",
                on: "activities",
                columns: ["appName"],
                ifNotExists: true
            )
        }

        try migrator.migrate(dbQueue)
    }

    // MARK: - Seed

    private func seedDefaultCategories() throws {
        try dbQueue.write { db in
            let count = try CategoryRule.fetchCount(db)
            guard count == 0 else { return }

            let defaults: [(String, String, String, String)] = [
                // Productive - Dev
                ("com.microsoft.VSCode", "bundle_id", "productive", "VS Code"),
                ("com.apple.dt.Xcode", "bundle_id", "productive", "Xcode"),
                ("com.apple.Terminal", "bundle_id", "productive", "터미널"),
                ("com.googlecode.iterm2", "bundle_id", "productive", "iTerm"),
                ("dev.warp.Warp-Stable", "bundle_id", "productive", "Warp"),
                ("github.com", "url_domain", "productive", "GitHub"),
                ("stackoverflow.com", "url_domain", "productive", "StackOverflow"),
                ("developer.apple.com", "url_domain", "productive", "Apple Docs"),
                ("docs.swift.org", "url_domain", "productive", "Swift Docs"),
                // Neutral
                ("classroom.google.com", "url_domain", "neutral", "Classroom"),
                ("docs.google.com", "url_domain", "neutral", "Google Docs"),
                ("notion.so", "url_domain", "neutral", "Notion"),
                ("slack.com", "url_domain", "neutral", "Slack"),
                ("mail.google.com", "url_domain", "neutral", "Gmail"),
                ("chatgpt.com", "url_domain", "neutral", "ChatGPT"),
                ("claude.ai", "url_domain", "neutral", "Claude"),
                // Waste
                ("youtube.com", "url_domain", "waste", "유튜브"),
                ("discord.com", "url_domain", "waste", "디스코드"),
                ("reddit.com", "url_domain", "waste", "레딧"),
                ("instagram.com", "url_domain", "waste", "인스타그램"),
                ("twitter.com", "url_domain", "waste", "트위터"),
                ("x.com", "url_domain", "waste", "트위터"),
                ("op.gg", "url_domain", "waste", "OP.GG"),
                ("namu.wiki", "url_domain", "waste", "나무위키"),
                ("dcinside.com", "url_domain", "waste", "디시인사이드"),
            ]

            for (pattern, matchType, category, label) in defaults {
                try CategoryRule(
                    pattern: pattern,
                    matchType: CategoryRule.MatchType(rawValue: matchType)!,
                    category: CategoryRule.Category(rawValue: category)!,
                    label: label
                ).insert(db)
            }
        }
    }

    // MARK: - Write

    func insertActivity(_ record: ActivityRecord) throws {
        try dbQueue.write { db in
            var r = record
            try r.insert(db)
        }
    }

    func insertCategory(_ rule: CategoryRule) throws {
        try dbQueue.write { db in
            try rule.insert(db)
        }
    }

    func deleteCategory(pattern: String) throws {
        try dbQueue.write { db in
            _ = try CategoryRule.filter(Column("pattern") == pattern).deleteAll(db)
        }
    }

    // MARK: - Read

    func activities(for date: Date) throws -> [ActivityRecord] {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 1, to: start)!

        return try dbQueue.read { db in
            try ActivityRecord
                .filter(Column("timestamp") >= start && Column("timestamp") < end)
                .order(Column("timestamp"))
                .fetchAll(db)
        }
    }

    func activities(from: Date, to: Date) throws -> [ActivityRecord] {
        return try dbQueue.read { db in
            try ActivityRecord
                .filter(Column("timestamp") >= from && Column("timestamp") < to)
                .order(Column("timestamp"))
                .fetchAll(db)
        }
    }

    func categories() throws -> [CategoryRule] {
        return try dbQueue.read { db in
            try CategoryRule.fetchAll(db)
        }
    }

    // MARK: - Maintenance

    func pruneOldRecords(olderThan days: Int) throws -> Int {
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date())!
        return try dbQueue.write { db in
            try ActivityRecord.filter(Column("timestamp") < cutoff).deleteAll(db)
        }
    }

    func recordCount() throws -> Int {
        return try dbQueue.read { db in
            try ActivityRecord.fetchCount(db)
        }
    }

    func databaseSize() throws -> Int64 {
        return try dbQueue.read { db in
            let row = try Row.fetchOne(db, sql: "SELECT page_count * page_size as size FROM pragma_page_count(), pragma_page_size()")
            return row?["size"] as? Int64 ?? 0
        }
    }
}
