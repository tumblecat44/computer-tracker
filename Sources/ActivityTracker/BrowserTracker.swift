import Foundation

final class BrowserTracker {
    private static let browserBundleIDs: Set<String> = [
        "com.google.Chrome",
        "com.google.Chrome.beta",
        "com.apple.Safari",
        "company.thebrowser.Browser",  // Arc
        "com.brave.Browser",
        "com.microsoft.edgemac",
    ]

    func isBrowser(_ bundleID: String) -> Bool {
        Self.browserBundleIDs.contains(bundleID)
    }

    func fetchCurrentTab(bundleID: String) -> BrowserInfo? {
        guard isBrowser(bundleID) else { return nil }

        let script: String
        if bundleID.hasPrefix("com.apple.Safari") {
            script = """
            tell application "Safari"
                if (count of windows) = 0 then return ""
                set u to URL of front document
                set t to name of front document
                return u & "\\n" & t
            end tell
            """
        } else {
            // Chromium-based (Chrome, Arc, Brave, Edge)
            let appName = appNameForBundle(bundleID)
            script = """
            tell application "\(appName)"
                if (count of windows) = 0 then return ""
                set u to URL of active tab of front window
                set t to title of active tab of front window
                return u & "\\n" & t
            end tell
            """
        }

        guard let result = runAppleScript(script), !result.isEmpty else { return nil }

        let parts = result.components(separatedBy: "\n")
        guard let url = parts.first, !url.isEmpty else { return nil }
        let title = parts.count > 1 ? parts[1] : ""
        let domain = extractDomain(from: url) ?? ""

        return BrowserInfo(url: url, title: title, domain: domain)
    }

    private func appNameForBundle(_ bundleID: String) -> String {
        switch bundleID {
        case "com.google.Chrome", "com.google.Chrome.beta": return "Google Chrome"
        case "company.thebrowser.Browser": return "Arc"
        case "com.brave.Browser": return "Brave Browser"
        case "com.microsoft.edgemac": return "Microsoft Edge"
        default: return "Google Chrome"
        }
    }

    private func runAppleScript(_ source: String) -> String? {
        // Wrap with 3-second timeout to prevent hang when browser is unresponsive
        let wrappedSource = "with timeout of 3 seconds\n\(source)\nend timeout"

        var error: NSDictionary?
        let script = NSAppleScript(source: wrappedSource)
        let result = script?.executeAndReturnError(&error)
        if error != nil { return nil }
        return result?.stringValue
    }
}
