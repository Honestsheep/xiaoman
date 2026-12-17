import AppKit

/// 日记存档：和 Godot 版同结构，第一次跑的时候把旧存档搬过来
final class DiaryStore {
    static let shared = DiaryStore()

    private(set) var data: [String: Any] = [:]
    private var saveURL: URL
    private var historyURL: URL
    /// 历史日记单独存一个文件：它一天才写一次，不该跟着"每 20 秒抖一下"的 today_facts 反复落盘
    private var historyCache: [[String: Any]] = []

    init() {
        let fm = FileManager.default
        let appSupport = Paths.appSupport
        try? fm.createDirectory(at: appSupport, withIntermediateDirectories: true)
        saveURL = appSupport.appendingPathComponent("save.json")
        historyURL = appSupport.appendingPathComponent("history.json")

        if !fm.fileExists(atPath: saveURL.path) {
            let legacy = fm.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/Godot/app_userdata/小满的日记/save.json")
            if let d = try? Data(contentsOf: legacy) {
                try? d.write(to: saveURL)
            }
        }
        if let d = try? Data(contentsOf: saveURL),
           let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            data = obj
        }
        loadHistory()
    }

    private func loadHistory() {
        if let d = try? Data(contentsOf: historyURL),
           let arr = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] {
            historyCache = arr
        }
        // 早几版把 history 塞在 save.json 里，搬到独立文件后从存档里去掉
        if let old = data["history"] as? [[String: Any]] {
            data.removeValue(forKey: "history")
            if historyCache.isEmpty { historyCache = old; saveHistory() }
        }
    }

    private func saveHistory() {
        guard let d = try? JSONSerialization.data(withJSONObject: historyCache,
                                                  options: [.prettyPrinted, .sortedKeys]) else { return }
        try? d.write(to: historyURL, options: [.atomic])
    }

    var name: String {
        get { (data["name"] as? String) ?? "" }
        set { data["name"] = newValue; save() }
    }
    var days: Int { (data["days"] as? Int) ?? 1 }
    var read: Int {
        get { (data["read"] as? Int) ?? 0 }
        set { data["read"] = newValue; save() }
    }
    var fontScale: CGFloat {
        get { CGFloat((data["font_scale"] as? Double) ?? 1.0) }
        set { data["font_scale"] = Double(newValue); save() }
    }
    var bubbleAlpha: CGFloat {
        get {
            let a = CGFloat((data["card_alpha"] as? Double) ?? 1.0)
            return min(1.0, max(0.25, a))
        }
        set { data["card_alpha"] = Double(newValue); save() }
    }
    var onTop: Bool {
        get { (data["on_top"] as? Bool) ?? true }
        set { data["on_top"] = newValue; save() }
    }
    /// 是否允许它自己四处溜达；关掉就原地待着
    var wander: Bool {
        get { (data["wander"] as? Bool) ?? true }
        set { data["wander"] = newValue; save() }
    }

    var quietUntil: Int {
        get { (data["quiet_until"] as? Int) ?? 0 }
        set { data["quiet_until"] = newValue; save() }
    }
    var uiScaleStored: CGFloat {
        get { CGFloat((data["ui_scale"] as? Double) ?? 0) }
        set { data["ui_scale"] = Double(newValue); save() }
    }

    var quiet: Bool { quietUntil > Int(Date().timeIntervalSince1970) }

    // MARK: - 今天

    static func todayKey() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    func ensureToday() {
        let today = Self.todayKey()
        if (data["today_date"] as? String) == today {
            if data["today_entries"] == nil { data["today_entries"] = [] }
            if data["days"] == nil { data["days"] = 1 }
            return
        }
        if let prev = data["today_date"] as? String {
            // 上一天的日记收进历史，别到零点就没了
            archive(prev)
            data["days"] = days + 1
        } else {
            // 全新安装是第 1 天（以前这里会算成第 2 天，first_day 那句永远出不来）
            data["days"] = 1
        }
        data["today_date"] = today
        data["today_entries"] = []
        data["today_facts"] = [:]
        data["read"] = 0
        save()
    }

    // MARK: - 历史日记

    /// 每天一条：{date: "yyyy-MM-dd", day: 第几天, entries: [...]}
    static let historyCap = 400

    var history: [[String: Any]] { historyCache }

    private func archive(_ date: String) {
        let list = entries
        guard !list.isEmpty else { return }
        guard !historyCache.contains(where: { ($0["date"] as? String) == date }) else { return }
        historyCache.append(["date": date, "day": days, "entries": list])
        if historyCache.count > Self.historyCap {
            historyCache.removeFirst(historyCache.count - Self.historyCap)
        }
        saveHistory()
    }

    // MARK: - 上次在的时间（用来判断"你走了多久"）

    var lastSeen: Int { (data["last_seen"] as? Int) ?? 0 }

    func touchLastSeen() {
        data["last_seen"] = Int(Date().timeIntervalSince1970)
        save()
    }

    var entries: [[String: Any]] { (data["today_entries"] as? [[String: Any]]) ?? [] }

    var unread: Int { max(0, entries.count - read) }

    func addEntry(_ text: String, expr: String) {
        var arr = entries
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        arr.append(["t": f.string(from: Date()), "e": expr, "text": text])
        data["today_entries"] = arr
        save()
    }

    // MARK: - 今天真实发生过的事

    var facts: [String: Any] { (data["today_facts"] as? [String: Any]) ?? [:] }

    func setFact(_ key: String, _ value: Any) {
        var f = facts
        f[key] = value
        data["today_facts"] = f
        save()
    }

    func bumpFact(_ key: String, _ by: Int) { setFact(key, factInt(key) + by) }
    func factInt(_ key: String) -> Int {
        if let n = facts[key] as? Int { return n }
        if let n = facts[key] as? NSNumber { return n.intValue }
        return 0
    }
    func factString(_ key: String) -> String { (facts[key] as? String) ?? "" }

    /// 各软件前台时长（秒）
    var factApps: [String: Int] {
        get {
            let d = (facts["apps"] as? [String: Any]) ?? [:]
            var out: [String: Int] = [:]
            for (k, v) in d { if let n = (v as? NSNumber)?.intValue { out[k] = n } }
            return out
        }
        set { setFact("apps", newValue) }
    }

    // MARK: - 我写的信

    var letters: [[String: Any]] { (data["letters"] as? [[String: Any]]) ?? [] }

    @discardableResult
    func addLetter(_ text: String) -> Int {
        var arr = letters
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm"
        arr.append(["t": text, "at": f.string(from: Date()), "echoes": 0])
        data["letters"] = arr
        data["last_letter_at"] = Int(Date().timeIntervalSince1970)
        save()
        return arr.count - 1
    }

    func markEchoed(_ index: Int) {
        var arr = letters
        guard arr.indices.contains(index) else { return }
        arr[index]["echoes"] = ((arr[index]["echoes"] as? Int) ?? 0) + 1
        data["letters"] = arr
        save()
    }

    /// 存一份纯文本到 ~/Documents/小满/我写的/
    func writeLetterFile(_ text: String) {
        let fm = FileManager.default
        let dir = SkinStore.root().appendingPathComponent("我写的")
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd-HHmm"
        let url = dir.appendingPathComponent(f.string(from: Date()) + ".txt")
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }

    func save() {
        guard let d = try? JSONSerialization.data(withJSONObject: data,
                                                  options: [.prettyPrinted, .sortedKeys]) else { return }
        // 原子写：写到一半崩掉也不会把存档写成半个文件
        try? d.write(to: saveURL, options: [.atomic])
    }
}
