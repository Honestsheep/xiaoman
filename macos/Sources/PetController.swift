import AppKit

final class PetController: NSObject, NSMenuDelegate {

    let petView = PetView(frame: NSRect(x: 0, y: 0, width: PetView.canvasW, height: PetView.canvasH))
    private(set) var petWindow: NSWindow!
    private let bubble = BubbleWindow()
    private let card = CardWindow()
    private let settings = SettingsWindow()
    private let reply = ReplyWindow()
    private let diary = DiaryStore.shared

    private var wanderTimer: Timer?
    private var speakTimer: Timer?
    private var walkTimer: Timer?
    private var entryTimer: Timer?
    private var homeX: CGFloat = 0
    private var cardOpen = false
    private var settingsOpen = false

    private static let posKey = "pet.windowOrigin"

    /// 皮肤放在「文稿」里，第一次读会被系统拦下来弹权限框。
    /// 放到后台读：团子先用默认样子出现，读到了再换，启动不会卡在沙盒那边。
    private func loadSkinAsync() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let cur = SkinStore.current()
            let all = SkinStore.all()
            DispatchQueue.main.async {
                guard let self = self else { return }
                if let cur = cur {
                    self.petView.skin = cur
                    self.petView.needsDisplay = true
                }
                guard all.isEmpty else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
                    guard let self = self, !self.diary.quiet else { return }
                    self.bubble.show(Lang.t("fallback.noDoc"),
                                     above: self.petView.headAnchor(), seconds: 8)
                }
            }
        }
    }

    func boot() {
        Story.load()
        let prevSeen = diary.lastSeen
        let firstToday = (diary.data["today_date"] as? String) != DiaryStore.todayKey()
        diary.ensureToday()
        makeWindow()
        updateBadge()
        petView.skin = .default
        loadSkinAsync()
        FactsTracker.shared.start()
        petView.start()
        bubbleAlphaApply()
        scheduleWander()
        scheduleSpeak(first: 14)
        scheduleEntries(first: 25)
        scheduleRemind()
        startIdleWatch()
        // 先打招呼（隔了很久回来时这句话会写进今天的第一条）
        greetOnLaunch(firstOfDay: firstToday, gapHours: gapHours(since: prevSeen))
        diary.touchLastSeen()
        // 今天还一条都没写，就补一条
        if diary.entries.isEmpty { writeEntry() }
        // 隔一会儿，翻一句你以前写过的话
        if !diary.letters.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 75) { [weak self] in
                guard let self, Double.random(in: 0...1) < 0.5,
                      let s = self.diary.letters.randomElement()?["t"] as? String else { return }
                _ = self.say("said_echo", str: String(s.prefix(22)), seconds: 9)
            }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(dayChanged),
                                              name: NSApplication.didBecomeActiveNotification, object: nil)
    }

    @objc private func dayChanged() {
        diary.ensureToday()
    }

    private func screenFrame() -> NSRect {
        // 用团子所在的那块屏，别用"主屏"
        (petWindow?.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    private func uiScale() -> CGFloat {
        let stored = diary.uiScaleStored
        if stored > 0 { return min(2.4, max(0.6, stored)) }
        let h = NSScreen.main?.visibleFrame.height ?? 900
        return min(2.0, max(1.0, h / 900))
    }

    private func makeWindow() {
        let s = uiScale()
        petView.uiScale = s
        let ds = s * PetView.artScale
        petView.frame = NSRect(x: 0, y: 0, width: PetView.canvasW * ds, height: PetView.canvasH * ds)
        let size = petView.frame.size
        petWindow = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                             styleMask: .borderless,
                             backing: .buffered, defer: false)
        petWindow.isOpaque = false
        petWindow.backgroundColor = .clear
        petWindow.hasShadow = false
        petWindow.level = .floating
        petWindow.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        petWindow.ignoresMouseEvents = false
        petWindow.contentView = petView
        // 窗口一动（拖动、溜达），气泡跟着走
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification,
                                              object: petWindow, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.bubble.follow(above: self.petView.headAnchor())
        }

        let screen = screenFrame()
        var origin = NSPoint(x: screen.midX - size.width / 2, y: screen.minY + 40)
        if let saved = UserDefaults.standard.string(forKey: Self.posKey) {
            let parts = saved.split(separator: ",").compactMap { Double($0) }
            if parts.count == 2 { origin = NSPoint(x: parts[0], y: parts[1]) }
            // 画布整体缩小后窗口变小了，把窗口往上补一点，脚还踩在原来的地面上
            origin.y += (PetView.canvasH - PetView.groundY) * (1 - PetView.artScale) * ds
        }
        origin.x = min(max(origin.x, screen.minX - 20), screen.maxX - size.width + 20)
        origin.y = min(max(origin.y, screen.minY - 10), screen.maxY - size.height + 40)
        petWindow.setFrameOrigin(origin)
        petWindow.orderFrontRegardless()
        homeX = origin.x
        applyOnTop()
    }

    private func applyOnTop() {
        petWindow?.level = diary.onTop ? .floating : .normal
    }

    private func bubbleAlphaApply() {
        BubbleView.bgAlpha = diary.bubbleAlpha
    }

    // MARK: - 位置

    func rememberPosition() {
        guard let w = petWindow else { return }
        UserDefaults.standard.set("\(w.frame.origin.x),\(w.frame.origin.y)", forKey: Self.posKey)
        homeX = w.frame.origin.x
    }

    // MARK: - 溜达

    private func scheduleWander() {
        wanderTimer?.invalidate()
        guard diary.wander else { wanderTimer = nil; return }
        wanderTimer = Timer.scheduledTimer(withTimeInterval: Double.random(in: 9...22), repeats: false) { [weak self] _ in
            self?.wanderStep()
            self?.scheduleWander()
        }
    }

    private func wanderStep() {
        guard diary.wander, walkTimer == nil, !cardOpen, !settingsOpen, !reply.isVisible else { return }
        let screen = screenFrame()
        let w = petWindow.frame
        let span: CGFloat = 300
        let lo = max(screen.minX + 20, homeX - span)
        let hi = min(screen.maxX - w.width - 20, homeX + span)
        guard hi > lo else { return }
        let target = CGFloat.random(in: lo...hi)
        if target <= screen.minX + 40 || target >= screen.maxX - w.width - 40 {
            if Date().timeIntervalSince(lastWallAt) > 300, say("wall", seconds: 4) {
                lastWallAt = Date()
            }
        }
        let from = w.origin.x
        guard abs(target - from) > 12 else { return }
        let dir: CGFloat = target > from ? 1 : -1
        walkTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] t in
            guard let self else { return }
            var f = self.petWindow.frame
            f.origin.x += 2 * dir
            if (dir > 0 && f.origin.x >= target) || (dir < 0 && f.origin.x <= target) {
                f.origin.x = target
                self.petWindow.setFrameOrigin(f.origin)
                t.invalidate()
                self.walkTimer = nil
                return
            }
            self.petWindow.setFrameOrigin(f.origin)
        }
        if let t = walkTimer { RunLoop.main.add(t, forMode: .common) }
    }

    /// 开关「四处走走」后立刻生效：关掉就停在原地，不再自己挪
    private func applyWander() {
        if diary.wander {
            scheduleWander()
        } else {
            wanderTimer?.invalidate()
            wanderTimer = nil
            walkTimer?.invalidate()
            walkTimer = nil
        }
    }

    // MARK: - 说话

    func scheduleSpeak(first: Double) {
        speakTimer?.invalidate()
        speakTimer = Timer.scheduledTimer(withTimeInterval: first, repeats: false) { [weak self] _ in
            self?.speakRandomly()
            self?.scheduleSpeak(first: Double.random(in: 240...420))
        }
    }

    private func speakRandomly() {
        guard !diary.quiet, !cardOpen, !settingsOpen else { return }
        let hour = Calendar.current.component(.hour, from: Date())
        let one = Story.pick(Story.slot(hour))
        guard let t = one["t"] else { return }
        petView.setExpression(one["e"] ?? "calm", hold: 8)
        bubble.show(t, above: petView.headAnchor(), seconds: 8)
    }

    // MARK: - 补上的小功能（悬停、久坐提醒、撞墙、躲起来）

    private var lastHoverAt = Date(timeIntervalSince1970: 0)
    private var lastWallAt = Date(timeIntervalSince1970: 0)
    private var hiddenHome: NSPoint?
    private var idleTimer: Timer?
    private var remindTimer: Timer?
    private var seenTick = 0

    /// 退出前：记住位置和"上次在的时间"，下次好算隔了多久
    func willTerminate() {
        rememberPosition()
        diary.touchLastSeen()
    }

    /// 统一出口：静音状态、面板打开时都不说话
    @discardableResult
    private func say(_ key: String, str: String? = nil, seconds: Double = 6) -> Bool {
        guard !diary.quiet, !cardOpen, !settingsOpen, !reply.isVisible else { return false }
        let one = Story.pick(key)
        guard var t = one["t"], !t.isEmpty else { return false }
        if let s = str { t = t.replacingOccurrences(of: "%s", with: s) }
        petView.setExpression(one["e"] ?? "calm", hold: 5)
        bubble.show(t, above: petView.headAnchor(), seconds: seconds)
        return true
    }

    /// 鼠标停上来：十分钟最多说一次
    func onHover() {
        guard Date().timeIntervalSince(lastHoverAt) > 600 else { return }
        if say("hover", seconds: 4) { lastHoverAt = Date() }
    }

    /// 久坐提醒：45–75 分钟一次，人不在就不提醒
    private func scheduleRemind() {
        remindTimer?.invalidate()
        remindTimer = Timer.scheduledTimer(withTimeInterval: Double.random(in: 2700...4500), repeats: false) { [weak self] _ in
            guard let self else { return }
            let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
            if idle < 300 { _ = self.say("remind", seconds: 8) }
            self.scheduleRemind()
        }
        if let t = remindTimer { RunLoop.main.add(t, forMode: .common) }
    }

    /// 太久没人动就躲到角落，回来再挪回原位
    private func startIdleWatch() {
        idleTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.checkIdle() }
        if let t = idleTimer { RunLoop.main.add(t, forMode: .common) }
    }

    private func checkIdle() {
        // 每 5 分钟记一次"我还在这儿"，下次启动才知道你走了多久
        seenTick += 1
        if seenTick % 5 == 0 { diary.touchLastSeen() }
        guard let w = petWindow else { return }
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        if idle > 1500, hiddenHome == nil, !cardOpen, !settingsOpen, !reply.isVisible {
            hiddenHome = w.frame.origin
            let screen = screenFrame()
            w.setFrameOrigin(NSPoint(x: screen.maxX - w.frame.width - 8, y: screen.minY + 22))
            _ = say("hide", seconds: 6)
        } else if idle < 60, let home = hiddenHome {
            w.setFrameOrigin(home)
            hiddenHome = nil
        }
    }

    /// 距上次在的时间（小时）。存档里的值不合理时按 0 算
    private func gapHours(since seen: Int) -> Int {
        guard seen > 0 else { return 0 }
        let gap = Int(Date().timeIntervalSince1970) - seen
        guard gap > 0, gap < 400 * 24 * 3600 else { return 0 }
        return gap / 3600
    }

    /// 开机问候：头一天用 first_day；隔了两天以上，先说"你走了多久"，再说别的
    private func greetOnLaunch(firstOfDay: Bool, gapHours: Int) {
        if diary.days == 1 {
            _ = say("first_day", seconds: 9)
            return
        }
        // 空缺本身就是这段时间里最大的事，让它先讲这件事
        if gapHours >= 48, let line = absenceLine(gapHours: gapHours) {
            if !diary.quiet {
                petView.setExpression(line.expr, hold: 9)
                bubble.show(line.text, above: petView.headAnchor(), seconds: 10)
            }
            // 同时写进今天的日记，翻卡片还能看到
            diary.addEntry(line.text, expr: line.expr)
            updateBadge()
            return
        }
        guard firstOfDay else { return }
        let hour = Calendar.current.component(.hour, from: Date())
        _ = say("greet_" + Story.slot(hour), seconds: 8)
    }

    private func absenceLine(gapHours: Int) -> (text: String, expr: String)? {
        let one = Story.absenceLine(gapHours: gapHours)
        guard let t = one["t"], !t.isEmpty else { return nil }
        return (t, one["e"] ?? "calm")
    }

    // MARK: - 点击节奏

    private var tapTimes: [TimeInterval] = []
    private var sessionStart: TimeInterval?
    private var lastTapAt: TimeInterval = 0
    private var saidThreeMin = false

    /// 正式是 180 秒；调试时可以用 XM_3MIN 改小
    private let threeMinSeconds: TimeInterval = {
        if let s = ProcessInfo.processInfo.environment["XM_3MIN"], let d = Double(s) { return d }
        return 180
    }()

    /// 短时间连点的处理。返回 true 表示这一下已经用这句话回应过了，不再走平常的摸头/翻日记
    @discardableResult
    private func registerTap() -> Bool {
        let now = Date().timeIntervalSince1970
        // 两次点击隔了 45 秒以上，就算新的一轮互动
        if lastTapAt > 0, now - lastTapAt > 45 { sessionStart = now; saidThreeMin = false }
        if sessionStart == nil { sessionStart = now }
        lastTapAt = now

        tapTimes = tapTimes.filter { now - $0 < 3.0 }
        tapTimes.append(now)
        if tapTimes.count >= 4 {
            // 三秒内第四下开始，只回一个字，别一句接一句地念叨
            petView.setExpression("look", hold: 2)
            bubble.show(Lang.t("fallback.tease"), above: petView.headAnchor(), seconds: 3)
            return true
        }

        if !saidThreeMin, let s = sessionStart, now - s >= threeMinSeconds {
            saidThreeMin = true
            petView.setExpression("shy", hold: 6)
            bubble.show(Lang.t("egg.threeMin"), above: petView.headAnchor(), seconds: 10)
            return true
        }
        return false
    }

    /// 只给截图用：把"这一轮互动"往前拨三分钟
    func testAgeSession() {
        sessionStart = Date().timeIntervalSince1970 - threeMinSeconds - 1
    }

    /// 只给截图用：把团子横向挪一段，验气泡跟不跟
    func testNudge(_ dx: CGFloat) {
        guard let w = petWindow else { return }
        w.setFrameOrigin(NSPoint(x: w.frame.origin.x + dx, y: w.frame.origin.y))
        rememberPosition()
    }

    /// 调试：把今天采集到的真实数据和能写出的句子打出来
    func testFactEntry() {
        FactsTracker.shared.flushNow()
        let f = FactsTracker.shared.snapshot()
        print("FACT hs=\(f.hours) m=\(f.minutes) sw=\(f.switches) away=\(f.away) idle=\(f.maxIdle) apps=\(f.uniqueApps) top=\(f.topApp):\(f.topMinutes) first=\(f.firstAt)")
        if let line = Story.factLine(f, used: []) { print("LINE \(line["t"] ?? "")") }
        else { print("LINE (数据还不够，暂时写不出)") }
    }

    /// 只给截图用：把一句话显示出来
    func testSpeak(_ t: String) {
        bubbleAlphaApply()
        bubble.show(t, above: petView.headAnchor(), seconds: 6)
    }

    /// 点它一下：如果今天有没读的见闻就先说一句"你回来啦"，再打开日记
    func tapPet() {
        if registerTap() { return }
        if diary.unread > 0 {
            let one = Story.pick("unread")
            let raw = one["t"] ?? Lang.t("fallback.diary")
            // 文案里的 %d 要换成真实的未读条数，不然会原样显示成 "%d"
            bubble.show(Story.fill(raw, diary.unread), above: petView.headAnchor(), seconds: 6)
            petView.setExpression("shy", hold: 4)
        } else {
            onHeadPat()
        }
    }

    // MARK: - 日记

    private func scheduleEntries(first: Double) {
        entryTimer?.invalidate()
        entryTimer = Timer.scheduledTimer(withTimeInterval: first, repeats: false) { [weak self] _ in
            self?.writeEntry()
            self?.scheduleEntries(first: Double.random(in: 2400...3600))
        }
        if let t = entryTimer { RunLoop.main.add(t, forMode: .common) }
    }

    private func writeEntry() {
        diary.ensureToday()
        let hour = Calendar.current.component(.hour, from: Date())
        // 夜里不写，等白天再说
        guard hour >= 7 && hour < 24 else { return }
        let list = Story.entriesForNow(hour: hour, days: diary.days)
        let written = Set(diary.entries.compactMap { $0["text"] as? String })

        // 先试着写一条"今天真发生过的事"，比随机句子有分量
        if Double.random(in: 0...1) < 0.62,
           let fact = Story.factLine(FactsTracker.shared.snapshot(), used: written),
           let t = fact["t"] {
            diary.addEntry(t, expr: fact["e"] ?? "calm")
            updateBadge()
            return
        }

        for one in list {
            guard let t = one["t"] else { continue }
            // 当天已经写过的句子不再重复；全都用过就今天到此为止
            if written.contains(t) { continue }
            diary.addEntry(t, expr: one["e"] ?? "calm")
            break
        }
        updateBadge()
    }

    private func updateBadge() {
        petView.badge = diary.unread
        petView.needsDisplay = true
    }

    func openCard() {
        cardOpen = true
        settingsOpen = false
        settings.orderOut(nil)
        bubble.hide()
        // 有未读从第一条未读开始；全读完了就从今天第一条开始回看
        browseIndex = diary.unread > 0 ? diary.read : 0
        updateBadge()
        advanceCard(keepIndex: true)
    }

    private var browseIndex = 0

    /// 卡片里能翻的东西：今天全天 + 前几天的日记，新的在前
    private func browseItems() -> [(header: String, body: String)] {
        var out: [(String, String)] = []
        let line: ([String: Any]) -> String = { e in "\(e["t"] ?? "")\(Lang.entrySeparator)\(e["text"] ?? "")" }
        for e in diary.entries { out.append((header(), line(e))) }
        for day in diary.history.reversed().prefix(6) {
            let d = day["date"] as? String ?? ""
            let hs = historyHeader(date: d, day: day["day"] as? Int ?? 0)
            for e in (day["entries"] as? [[String: Any]]) ?? [] {
                out.append((hs, line(e)))
            }
        }
        return out
    }

    /// "小小 · 12 月 9 日 · 第 3 天" / "Xiaoman · Dec 9 · Day 3"
    private func composeHeader(month: Int, day: Int, dayNo: Int) -> String {
        var parts: [String] = []
        if !diary.name.isEmpty { parts.append(diary.name) }
        parts.append(Lang.monthDay(month: month, day: day))
        if dayNo > 0 { parts.append(Lang.t("card.day", int: dayNo)) }
        return parts.joined(separator: " · ")
    }

    private func historyHeader(date: String, day: Int) -> String {
        let parts = date.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return date }
        return composeHeader(month: parts[1], day: parts[2], dayNo: day)
    }

    /// 卡片里逐条翻：点一下翻下一条，今天的读完了接着翻前几天的
    func advanceCard(keepIndex: Bool = false) {
        diary.ensureToday()
        let items = browseItems()
        guard !items.isEmpty else {
            card.show(header: header(), body: Lang.t("card.empty"), hint: Lang.t("card.hintCollapse"),
                      above: petView.headAnchor())
            return
        }
        if !keepIndex { browseIndex += 1 }
        if browseIndex < 0 || browseIndex >= items.count {
            browseIndex = 0
            diary.read = diary.entries.count
            card.hide()
            cardOpen = false
            updateBadge()
            return
        }
        // 翻到今天的某条，就把它之前的都算已读；翻以前的日记不动已读
        if browseIndex < diary.entries.count {
            diary.read = max(diary.read, browseIndex + 1)
        }
        let it = items[browseIndex]
        card.show(header: it.header, body: it.body,
                  hint: browseIndex + 1 < items.count ? Lang.t("card.hintNext", int: browseIndex + 1).replacingOccurrences(of: "%d", with: "\(items.count)") : "\(browseIndex + 1)/\(items.count)",
                  above: petView.headAnchor())
        updateBadge()
    }

    func closeCard() {
        card.hide()
        cardOpen = false
        if Double.random(in: 0...1) < 0.35 { say("diary_ack", seconds: 5) }
    }

    private func header() -> String {
        let c = Calendar.current
        let m = c.component(.month, from: Date())
        let d = c.component(.day, from: Date())
        return composeHeader(month: m, day: d, dayNo: diary.days)
    }

    // MARK: - 回信

    func openReply() {
        card.hide(); cardOpen = false
        bubble.hide()
        reply.onSubmit = { [weak self] text in self?.sendLetter(text) }
        reply.open(above: petView.headAnchor(), scale: petView.uiScale)
    }

    func sendLetterForTest(_ t: String) { sendLetter(t) }

    private func sendLetter(_ text: String) {
        let idx = diary.addLetter(text)
        diary.writeLetterFile(text)

        // 它马上回一句
        if let ack = Story.pick("letter_ack").nonEmpty {
            petView.setExpression(ack["e"] ?? "shy", hold: 6)
            bubble.show(ack["t"] ?? Lang.t("fallback.ack"), above: petView.headAnchor(), seconds: 6)
        }

        // 这句话会被写进今天的日记（模板 letter_echo，%s 换成你的原话）
        if let echo = Story.pick("letter_echo").nonEmpty {
            let short = String(text.prefix(22))
            var t = (echo["t"] ?? "%s").replacingOccurrences(of: "%s", with: short)
            if !t.hasSuffix("。"), !t.hasSuffix("！"), !t.hasSuffix("？"), !t.hasSuffix("…"),
           !t.hasSuffix("."), !t.hasSuffix("!"), !t.hasSuffix("?") { t += Lang.isChinese ? "。" : "." }
            diary.addEntry(t, expr: echo["e"] ?? "shy")
            diary.markEchoed(idx)
            updateBadge()
        }
    }

    // MARK: - 设置

    func openSettings() {
        guard !settingsOpen else { settings.orderOut(nil); settingsOpen = false; return }
        card.hide()
        cardOpen = false
        bubble.hide()
        settingsOpen = true
        settings.onFont = { [weak self] v in
            DiaryStore.shared.fontScale = v
            self?.updateBadge()
        }
        settings.onTop = { [weak self] v in
            DiaryStore.shared.onTop = v
            self?.applyOnTop()
        }
        settings.onQuiet = { _ in }
        settings.onWander = { [weak self] _ in self?.applyWander() }
        settings.onScale = { [weak self] v in self?.changeScale(v) }
        bubble.onClick = { [weak self] in self?.openCard() }
        settings.onAlpha = { [weak self] _ in
            guard let self else { return }
            self.bubbleAlphaApply()
            // 正在说话就就地重画，没说话就弹一句让你当场看效果
            if self.bubble.isVisible {
                self.bubble.redraw()
            } else {
                self.bubble.show(Lang.t("scale.ask"), above: self.petView.headAnchor(), seconds: 4)
            }
        }
        settings.onSkin = { [weak self] dir in self?.applySkin(dir) }
        settings.onSleep = { NSApp.terminate(nil) }
        settings.show(above: petView.headAnchor())
    }

    private func changeScale(_ v: CGFloat) {
        let old = petWindow.frame
        let s: CGFloat = v > 0 ? v : uiScale()
        diary.uiScaleStored = v
        petView.uiScale = s
        let size = NSSize(width: PetView.canvasW * s, height: PetView.canvasH * s)
        petView.frame = NSRect(origin: .zero, size: size)
        var f = old
        f.origin.y = old.maxY - size.height   // 脚底不动
        f.size = size
        let scr = screenFrame()
        f.origin.y = min(max(f.origin.y, scr.minY - 10), scr.maxY - size.height + 40)
        petWindow.setFrame(f, display: true)
        petView.needsDisplay = true
        if settingsOpen { settings.orderOut(nil); settingsOpen = false; openSettings() }
    }

    private func applySkin(_ dir: String) {
        if let s = Skin.load(from: SkinStore.skinRoot.appendingPathComponent(dir)) {
            petView.skin = s
            petView.needsDisplay = true
        }
        if settingsOpen { settings.orderOut(nil); settingsOpen = false; openSettings() }
    }

    // MARK: - 交互

    func onHeadPat() {
        guard let one = Story.pick("pet_head").isEmpty ? Story.pick("idle").isEmpty ? nil : Story.pick("idle") : Story.pick("pet_head") else {
            bubble.show(Lang.t("fallback.here"), above: petView.headAnchor(), seconds: 4)
            return
        }
        petView.setExpression(one["e"] ?? "happy", hold: 5)
        bubble.show(one["t"] ?? Lang.t("fallback.said"), above: petView.headAnchor(), seconds: 5)
    }

    func showMenu(for event: NSEvent, in view: NSView) {
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(withTitle: Lang.t("menu.pat"), action: #selector(menuPat), keyEquivalent: "").target = self
        menu.addItem(withTitle: Lang.t("menu.speak"), action: #selector(menuSpeak), keyEquivalent: "").target = self
        menu.addItem(withTitle: diary.unread > 0 ? Lang.t("menu.diaryUnread", int: diary.unread) : Lang.t("menu.diary"),
                     action: #selector(menuCard), keyEquivalent: "").target = self
        menu.addItem(withTitle: Lang.t("menu.reply"), action: #selector(menuReply), keyEquivalent: "").target = self
        menu.addItem(withTitle: Lang.t(diary.name.isEmpty ? "menu.name" : "menu.rename"),
                     action: #selector(menuName), keyEquivalent: "").target = self
        menu.addItem(withTitle: Lang.t(diary.wander ? "menu.stay" : "menu.wander"),
                     action: #selector(menuToggleWander), keyEquivalent: "").target = self
        menu.addItem(withTitle: Lang.t("menu.settings"), action: #selector(menuSettings), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: Lang.t("menu.quit"), action: #selector(menuQuit), keyEquivalent: "q").target = self
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }

    @objc private func menuPat() { onHeadPat() }
    @objc private func menuSpeak() { speakRandomly() }
    @objc private func menuCard() { openCard() }
    @objc private func menuToggleWander() {
        diary.wander.toggle()
        applyWander()
        settings.syncWander()
        if diary.wander {
            wanderStep()
        } else {
            say("stay")
        }
    }

    @objc private func menuSettings() { openSettings() }
    @objc private func menuReply() { openReply() }

    /// 起名字：名字会进日记卡片的开头，它也会念一遍
    @objc private func menuName() {
        let alert = NSAlert()
        alert.messageText = diary.name.isEmpty ? Lang.t("name.ask") : Lang.t("name.current", str: diary.name)
        alert.informativeText = Lang.t("name.tip")
        alert.addButton(withTitle: Lang.t("name.ok"))
        alert.addButton(withTitle: Lang.t("name.cancel"))
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.stringValue = diary.name
        field.placeholderString = Lang.t("name.placeholder")
        field.font = Theme.font(13)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.window.level = .floating
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let v = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return }
        diary.name = String(v.prefix(Lang.isChinese ? 8 : 16))
        petView.poke()
        _ = say("named", str: diary.name, seconds: 8)
    }

    @objc private func menuQuit() { NSApp.terminate(nil) }
}
