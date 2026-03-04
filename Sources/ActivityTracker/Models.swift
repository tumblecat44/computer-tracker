import Foundation
import GRDB

// MARK: - ActivityRecord

struct ActivityRecord: Codable, FetchableRecord, MutablePersistableRecord {
    static let databaseTableName = "activities"

    var id: Int64?
    var timestamp: Date
    var appName: String
    var bundleID: String
    var windowTitle: String?
    var browserURL: String?
    var browserTitle: String?
    var idleSeconds: Double
    var isIdle: Bool

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

// MARK: - CategoryRule

struct CategoryRule: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "categories"

    var id: Int64?
    var pattern: String
    var matchType: MatchType
    var category: Category
    var label: String?

    enum MatchType: String, Codable, DatabaseValueConvertible {
        case bundleID = "bundle_id"
        case urlDomain = "url_domain"
        case appName = "app_name"
    }

    enum Category: String, Codable, DatabaseValueConvertible, CaseIterable {
        case productive
        case neutral
        case waste
        case uncategorized
    }
}

// MARK: - AppInfo (internal, not persisted)

struct AppInfo: Sendable {
    let name: String
    let bundleID: String
    let pid: pid_t
}

// MARK: - BrowserInfo (internal, not persisted)

struct BrowserInfo: Sendable {
    let url: String
    let title: String
    let domain: String
}

// MARK: - Helpers

func extractDomain(from urlString: String) -> String? {
    guard let components = URLComponents(string: urlString),
          let host = components.host else { return nil }
    let domain = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    return domain
}
