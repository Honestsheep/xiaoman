import AppKit

/// 今天真实发生过什么：亮机多久、切了多少次窗口、在哪个软件里待最久、离开了几次
final class FactsTracker {
    static let shared = FactsTracker()

    private let store = DiaryStore.shared
    private var timer: Timer?
    private var lastTick = Date()
    private var currentApp = ""
    /// 还没写进存档的时长（人真的在的时候才累加）
    private var pending: [String: Int] = [:]
    /// 当前这段"连续待在某个软件里"的长度，用来算 longest_single
    private var stretchApp = ""
    private var stretchSecs = 0
    private var ticksSinceFlush = 0
    private var wasAway = false
    private var started = false

    func start() {
        guard !started else { return }
        started = true
        store.ensureToday()
        currentApp = frontAppName()
        lastTick = Date()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appSwitched(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        let t = Timer(timeInterval: 20, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        tick()
    }

    private func frontAppName() -> String {
        NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
    }

    @objc private func appSwitched(_ note: Notification) {
        flushApp()
        if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
           let n = app.localizedName, !n.isEmpty {
            currentApp = n
        } else {
            currentApp = frontAppName()
        }
        stretchSecs = 0
        stretchApp = currentApp
        store.bumpFact("switches", 1)
    }

    /// 把攒着的时长写进存档。只在切软件、写日记、每 5 分钟结算一次，不用每秒存盘
    private func flushApp() {
        guard !pending.isEmpty else { return }
        var apps = store.factApps
        for (k, v) in pending { apps[k] = (apps[k] ?? 0) + v }
        store.factApps = apps
        pending.removeAll()
    }

    func flushNow() { flushApp() }

    private func tick() {
        let now = Date()
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        if idle < 120 {
            let delta = Int(now.timeIntervalSince(lastTick))
            if delta > 0 {
                // 只有人真的在电脑前，这段时间才算"用过"
                let secs = min(delta, 60)
                store.bumpFact("active_seconds", secs)
                if !currentApp.isEmpty { pending[currentApp, default: 0] += secs }
                if stretchApp != currentApp { stretchApp = currentApp; stretchSecs = 0 }
                stretchSecs += secs
                if stretchSecs > store.factInt("longest_single") {
                    store.setFact("longest_single", stretchSecs)
                    store.setFact("longest_app", stretchApp)
                }
            }
            if store.factString("first_at").isEmpty {
                let f = DateFormatter()
                f.dateFormat = "HH:mm"
                store.setFact("first_at", f.string(from: now))
            }
            wasAway = false
        } else if idle >= 300 {
            if !wasAway {
                wasAway = true
                store.bumpFact("away_count", 1)
            }
            stretchSecs = 0
            if Int(idle) > store.factInt("max_idle") { store.setFact("max_idle", Int(idle)) }
        }
        lastTick = now
        ticksSinceFlush += 1
        if ticksSinceFlush >= 15 { ticksSinceFlush = 0; flushApp() }
    }

    /// 给日记用的一份快照
    func snapshot() -> Story.DayFacts {
        flushApp()
        var f = Story.DayFacts()
        let secs = store.factInt("active_seconds")
        f.hours = secs / 3600
        f.minutes = (secs % 3600) / 60
        f.switches = store.factInt("switches")
        f.away = store.factInt("away_count")
        f.maxIdle = store.factInt("max_idle") / 60
        let apps = store.factApps
        f.uniqueApps = apps.count
        if let top = apps.max(by: { $0.value < $1.value }) {
            f.topApp = top.key
            f.topMinutes = top.value / 60
        }
        f.firstAt = store.factString("first_at")
        return f
    }
}
