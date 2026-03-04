import Foundation

final class CategoryEngine {
    private var rules: [CategoryRule] = []
    private let db: Database

    init(db: Database) throws {
        self.db = db
        try reload()
    }

    func reload() throws {
        rules = try db.categories()
    }

    func categorize(_ record: ActivityRecord) -> CategoryRule.Category {
        // Priority 1: URL domain match (most specific)
        if let url = record.browserURL, let domain = extractDomain(from: url) {
            if let rule = findRule(pattern: domain, type: .urlDomain) {
                return rule.category
            }
            // Try parent domain: "mail.google.com" → check "google.com"
            let parts = domain.split(separator: ".")
            if parts.count > 2 {
                let parent = parts.suffix(2).joined(separator: ".")
                if let rule = findRule(pattern: parent, type: .urlDomain) {
                    return rule.category
                }
            }
        }

        // Priority 2: Bundle ID match
        if let rule = findRule(pattern: record.bundleID, type: .bundleID) {
            return rule.category
        }

        // Priority 3: App name match
        if let rule = findRule(pattern: record.appName, type: .appName) {
            return rule.category
        }

        return .uncategorized
    }

    func label(for record: ActivityRecord) -> String? {
        if let url = record.browserURL, let domain = extractDomain(from: url) {
            if let rule = findRule(pattern: domain, type: .urlDomain) {
                return rule.label
            }
        }
        if let rule = findRule(pattern: record.bundleID, type: .bundleID) {
            return rule.label
        }
        return nil
    }

    private func findRule(pattern: String, type: CategoryRule.MatchType) -> CategoryRule? {
        rules.first { $0.pattern == pattern && $0.matchType == type }
    }
}
