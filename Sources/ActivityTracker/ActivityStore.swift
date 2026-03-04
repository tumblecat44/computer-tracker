import Foundation

final class ActivityStore: AppTrackerDelegate {
    private let db: Database
    private let browserTracker = BrowserTracker()
    private let idleDetector = IdleDetector()
    private let appTracker = AppTracker()
    private var pollTimer: DispatchSourceTimer?

    // Thread-safe state access via serial queue
    private let stateQueue = DispatchQueue(label: "ActivityStore.state")
    private var currentAppInfo: AppInfo?
    private var lastRecord: (appName: String, browserDomain: String?, isIdle: Bool)?

    init(db: Database) {
        self.db = db
        appTracker.delegate = self
    }

    func start() {
        appTracker.start()
        startPollTimer()
        log("ActivityStore started")
    }

    func stop() {
        appTracker.stop()
        pollTimer?.cancel()
        pollTimer = nil
        log("ActivityStore stopped")
    }

    // MARK: - AppTrackerDelegate

    func appTracker(_ tracker: AppTracker, didActivate app: AppInfo) {
        stateQueue.sync { currentAppInfo = app }
        log("App switched: \(app.name) (\(app.bundleID))")
        recordSnapshot(reason: "app_switch")
    }

    // MARK: - Poll Timer

    private func startPollTimer() {
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        timer.schedule(deadline: .now() + 5, repeating: 5)
        timer.setEventHandler { [weak self] in
            self?.recordSnapshot(reason: "poll")
        }
        timer.resume()
        pollTimer = timer
    }

    // MARK: - Record

    private func recordSnapshot(reason: String) {
        let app: AppInfo? = stateQueue.sync { currentAppInfo }
        guard let app else { return }

        let idle = idleDetector.currentIdleTime()
        let isIdle = idle > idleDetector.idleThreshold

        var browserInfo: BrowserInfo?
        if browserTracker.isBrowser(app.bundleID) {
            browserInfo = browserTracker.fetchCurrentTab(bundleID: app.bundleID)
        }

        let domain = browserInfo?.domain

        // Deduplicate: skip if same app + domain + idle state (for poll records only)
        if reason == "poll" {
            let last: (appName: String, browserDomain: String?, isIdle: Bool)? = stateQueue.sync { lastRecord }
            if let last,
               last.appName == app.name,
               last.browserDomain == domain,
               last.isIdle == isIdle
            {
                return
            }
        }

        stateQueue.sync { lastRecord = (appName: app.name, browserDomain: domain, isIdle: isIdle) }

        let record = ActivityRecord(
            timestamp: Date(),
            appName: app.name,
            bundleID: app.bundleID,
            windowTitle: nil,
            browserURL: browserInfo?.url,
            browserTitle: browserInfo?.title,
            idleSeconds: idle,
            isIdle: isIdle
        )

        do {
            try db.insertActivity(record)
            if reason == "app_switch" {
                log("Recorded: \(app.name)\(domain.map { " (\($0))" } ?? "")")
            }
        } catch {
            log("DB write error: \(error)")
        }
    }

    private func log(_ message: String) {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        print("[\(df.string(from: Date()))] \(message)")
    }
}
