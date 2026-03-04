import AppKit

protocol AppTrackerDelegate: AnyObject {
    func appTracker(_ tracker: AppTracker, didActivate app: AppInfo)
}

final class AppTracker {
    weak var delegate: AppTrackerDelegate?

    func start() {
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(activeAppChanged(_:)),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )

        // Record the current app immediately on start
        if let app = currentApp() {
            delegate?.appTracker(self, didActivate: app)
        }
    }

    func stop() {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    func currentApp() -> AppInfo? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        guard app.activationPolicy == .regular else { return nil }
        return AppInfo(
            name: app.localizedName ?? "Unknown",
            bundleID: app.bundleIdentifier ?? "",
            pid: app.processIdentifier
        )
    }

    @objc private func activeAppChanged(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey]
                as? NSRunningApplication else { return }
        guard app.activationPolicy == .regular else { return }

        let info = AppInfo(
            name: app.localizedName ?? "Unknown",
            bundleID: app.bundleIdentifier ?? "",
            pid: app.processIdentifier
        )
        delegate?.appTracker(self, didActivate: info)
    }
}
