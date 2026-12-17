import AppKit

/// 设置里的小圆角按钮
final class PillButton: NSButton {
    var onTap: (() -> Void)?
    private var selected = false

    init(title: String, selected: Bool = false) {
        super.init(frame: .zero)
        self.title = title
        bezelStyle = .regularSquare
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 9
        font = Theme.font(12)
        setButtonType(.momentaryChange)
        self.selected = selected
        refreshLook()
        target = self
        action = #selector(tap)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func refreshLook() {
        layer?.backgroundColor = (selected ? Theme.pillOn : Theme.pillOff).cgColor
        let attrs: [NSAttributedString.Key: Any] = [
            .font: Theme.font(12),
            .foregroundColor: selected ? NSColor.white : Theme.ink,
        ]
        attributedTitle = NSAttributedString(string: title, attributes: attrs)
    }

    func setSelected(_ v: Bool) { selected = v; refreshLook() }

    override var intrinsicContentSize: NSSize {
        let w = (title as NSString).size(withAttributes: [.font: Theme.font(12)]).width + 22
        return NSSize(width: max(38, w), height: 24)
    }

    @objc private func tap() { onTap?() }
}

/// 设置面板：字号 / 置顶 / 今天先别说话 / 大小 / 对话框 / 皮肤
final class SettingsWindow: NSPanel {
    var onFont: ((CGFloat) -> Void)?
    var onTop: ((Bool) -> Void)?
    var onWander: ((Bool) -> Void)?
    var onQuiet: ((Bool) -> Void)?
    var onScale: ((CGFloat) -> Void)?
    var onAlpha: ((CGFloat) -> Void)?
    var onSkin: ((String) -> Void)?
    var onSleep: (() -> Void)?

    private let box = NSStackView()
    private var fontBtns: [PillButton] = []
    private var topBtn: PillButton!
    private var wanderBtn: PillButton!
    private var quietBtn: PillButton!
    private var scaleBtns: [PillButton] = []
    private var alphaBtns: [PillButton] = []
    private var skinBtns: [PillButton] = []
    private var skins: [Skin] = []
    private var scaleSel: CGFloat = -1

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 372, height: 300),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]

        let bg = NSView()
        bg.wantsLayer = true
        bg.layer?.backgroundColor = Theme.cardBG.cgColor
        bg.layer?.cornerRadius = 16
        bg.layer?.borderWidth = 1
        bg.layer?.borderColor = Theme.cardEdge.cgColor
        contentView = bg

        box.orientation = .vertical
        box.alignment = .leading
        box.spacing = 9
        box.translatesAutoresizingMaskIntoConstraints = false
        bg.addSubview(box)
        NSLayoutConstraint.activate([
            box.leadingAnchor.constraint(equalTo: bg.leadingAnchor, constant: 20),
            box.trailingAnchor.constraint(equalTo: bg.trailingAnchor, constant: -20),
            box.topAnchor.constraint(equalTo: bg.topAnchor, constant: 16),
        ])
        build()
    }

    private func label(_ t: String, _ size: CGFloat = 12) -> NSTextField {
        let l = NSTextField(labelWithString: t)
        l.font = Theme.font(size)
        l.textColor = Theme.cardDim
        return l
    }

    private func row(_ title: String, _ pills: [PillButton]) -> NSStackView {
        let r = NSStackView()
        r.orientation = .horizontal
        r.spacing = 6
        r.alignment = .centerY
        let l = label(title, 12)
        l.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        r.addArrangedSubview(l)
        l.widthAnchor.constraint(equalToConstant: 104).isActive = true
        pills.forEach { r.addArrangedSubview($0) }
        return r
    }

    private func build() {
        let title = NSTextField(labelWithString: Lang.t("settings.title"))
        title.font = Theme.font(14, weight: .medium)
        title.textColor = Theme.ink
        box.addArrangedSubview(title)
        box.setCustomSpacing(14, after: title)

        let fs = DiaryStore.shared.fontScale
        var f: [PillButton] = []
        for (t, v) in [(Lang.t("settings.small"), 0.85), (Lang.t("settings.medium"), 1.0), (Lang.t("settings.large"), 1.15)] {
            let b = PillButton(title: t, selected: abs(fs - v) < 0.01)
            b.onTap = { [weak self] in
                self?.onFont?(v)
                f.forEach { $0.setSelected($0.title == t) }
            }
            f.append(b)
        }
        fontBtns = f
        box.addArrangedSubview(row(Lang.t("settings.font"), f))

        topBtn = PillButton(title: Lang.t(DiaryStore.shared.onTop ? "settings.on" : "settings.off"), selected: DiaryStore.shared.onTop)
        topBtn.onTap = { [weak self] in
            let v = !(DiaryStore.shared.onTop)
            DiaryStore.shared.onTop = v
            self?.topBtn.title = Lang.t(v ? "settings.on" : "settings.off")
            self?.topBtn.setSelected(v)
            self?.onTop?(v)
        }
        box.addArrangedSubview(row(Lang.t("settings.top"), [topBtn]))

        wanderBtn = PillButton(title: Lang.t(DiaryStore.shared.wander ? "settings.on" : "settings.off"),
                               selected: DiaryStore.shared.wander)
        wanderBtn.onTap = { [weak self] in
            let v = !DiaryStore.shared.wander
            DiaryStore.shared.wander = v
            self?.wanderBtn.title = Lang.t(v ? "settings.on" : "settings.off")
            self?.wanderBtn.setSelected(v)
            self?.onWander?(v)
        }
        box.addArrangedSubview(row(Lang.t("settings.wander"), [wanderBtn]))

        quietBtn = PillButton(title: Lang.t(DiaryStore.shared.quiet ? "settings.on" : "settings.off"),
                              selected: DiaryStore.shared.quiet)
        quietBtn.onTap = { [weak self] in
            let v = !DiaryStore.shared.quiet
            DiaryStore.shared.quietUntil = v ? Int(Date().timeIntervalSince1970) + 24 * 3600 : 0
            self?.quietBtn.setSelected(v)
            self?.onQuiet?(v)
        }
        box.addArrangedSubview(row(Lang.t("settings.quiet"), [quietBtn]))

        var sc: [PillButton] = []
        for (t, v) in [(Lang.t("settings.auto"), -1.0), (Lang.t("settings.small"), 1.0), (Lang.t("settings.medium"), 1.3), (Lang.t("settings.large"), 1.7)] {
            let cur = DiaryStore.shared.uiScaleStored
            let sel = abs(cur - v) < 0.001
            let b = PillButton(title: t, selected: sel)
            b.onTap = { [weak self] in
                DiaryStore.shared.uiScaleStored = v
                sc.forEach { $0.setSelected($0.title == t) }
                self?.onScale?(CGFloat(v))
            }
            sc.append(b)
        }
        scaleBtns = sc
        box.addArrangedSubview(row(Lang.t("settings.petSize"), sc))

        var al: [PillButton] = []
        let ca = DiaryStore.shared.bubbleAlpha
        for (t, v) in [(Lang.t("settings.bubbleClear"), 1.0), (Lang.t("settings.bubbleLight"), 0.6), (Lang.t("settings.bubbleFaint"), 0.32)] {
            let b = PillButton(title: t, selected: abs(ca - v) < 0.02)
            b.onTap = { [weak self] in
                DiaryStore.shared.bubbleAlpha = CGFloat(v)
                al.forEach { $0.setSelected($0.title == t) }
                self?.onAlpha?(CGFloat(v))
            }
            al.append(b)
        }
        alphaBtns = al
        box.addArrangedSubview(row(Lang.t("settings.bubble"), al))
    }

    /// 从右键菜单改了开关，面板里的按钮跟着同步
    func syncWander() {
        wanderBtn?.title = Lang.t(DiaryStore.shared.wander ? "settings.on" : "settings.off")
        wanderBtn?.setSelected(DiaryStore.shared.wander)
    }

    /// 皮肤一排，多了换行
    private var skinsLoaded = false
    private func reloadSkins() {
        // 皮肤在「文稿」里，读盘会触发权限框；等真的打开设置再读，别拖累启动
        guard !skinsLoaded else { return }
        skinsLoaded = true
        skins = SkinStore.allOrFallback().sorted { a, b in
            let order = ["小满", "黑白", "双马尾", "蓝发", "浅蓝"]
            let ia = order.firstIndex(of: a.name) ?? 99
            let ib = order.firstIndex(of: b.name) ?? 99
            return ia == ib ? a.name < b.name : ia < ib
        }
        let curName = SkinStore.currentDirName()
        var lines: [[PillButton]] = []
        var line: [PillButton] = []
        var width: CGFloat = 104
        for s in skins {
            let title = Lang.skinName(s.name)
            let b = PillButton(title: title, selected: s.dir?.lastPathComponent == curName)
            b.onTap = { [weak self] in
                guard let self = self, let d = s.dir else { return }
                SkinStore.setCurrent(d.lastPathComponent)
                self.skinBtns.forEach { $0.setSelected($0.title == title) }
                self.onSkin?(d.lastPathComponent)
            }
            skinBtns.append(b)
            let w = b.intrinsicContentSize.width + 6
            if width + w > 316, !line.isEmpty {
                lines.append(line); line = []; width = 104
            }
            line.append(b); width += w
        }
        if !line.isEmpty { lines.append(line) }
        for (i, l) in lines.enumerated() {
            let pills = l
            if i == 0 {
                let lbl = label(Lang.t("settings.skin"))
                lbl.widthAnchor.constraint(equalToConstant: 104).isActive = true
                let r = NSStackView()
                r.orientation = .horizontal; r.spacing = 6; r.alignment = .centerY
                r.addArrangedSubview(lbl)
                pills.forEach { r.addArrangedSubview($0) }
                box.addArrangedSubview(r)
            } else {
                let r = NSStackView()
                r.orientation = .horizontal; r.spacing = 6; r.alignment = .centerY
                let lbl = NSView()
                lbl.widthAnchor.constraint(equalToConstant: 104).isActive = true
                r.addArrangedSubview(lbl)
                pills.forEach { r.addArrangedSubview($0) }
                box.addArrangedSubview(r)
            }
        }
        box.setCustomSpacing(14, after: box.arrangedSubviews.last!)

        let sleep = PillButton(title: Lang.t("settings.quit"))
        sleep.onTap = { [weak self] in self?.onSleep?() }
        box.addArrangedSubview(sleep)
    }

    /// 放在团子头顶正上方；放不下就偏左/偏右，绝不挡身体
    override var canBecomeKey: Bool { true }

    func show(above petFrame: NSRect) {
        reloadSkins()
        contentView?.layoutSubtreeIfNeeded()
        let h = box.fittingSize.height + 22
        let size = NSSize(width: 372, height: h)
        setContentSize(size)
        var origin = NSPoint(x: petFrame.midX - size.width / 2, y: petFrame.maxY + 10)
        // 按团子所在的那块屏夹，别跑到主屏去
        let probe = NSRect(x: petFrame.midX, y: petFrame.maxY, width: 1, height: 1)
        if let scr = (NSScreen.screens.first { $0.frame.intersects(probe) } ?? NSScreen.main)?.visibleFrame {
            if origin.y + size.height > scr.maxY - 6 {
                origin.y = max(scr.minY + 6, petFrame.maxY + 12)
            }
            origin.x = min(max(origin.x, scr.minX + 8), scr.maxX - size.width - 8)
        }
        setFrame(NSRect(origin: origin, size: size), display: true)
        orderFrontRegardless()
    }
}
