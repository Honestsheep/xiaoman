import AppKit

/// 回信：一小块输入窗，浮在头顶，写一句给它
final class ReplyWindow: NSPanel, NSTextViewDelegate {
    private let bg = NSView()
    private let textView = NSTextView()
    private let scroll = NSScrollView()
    private let field = NSView()
    private let hint = NSTextField(labelWithString: Lang.t("reply.hint"))
    private let send = PillButton(title: Lang.t("reply.send"), selected: true)
    var onSubmit: ((String) -> Void)?
    var onCancel: (() -> Void)?

    private static let baseSize = NSSize(width: 300, height: 172)
    private var scale: CGFloat = 1.0
    private var boxSize = ReplyWindow.baseSize
    private var titleLabel = NSTextField(labelWithString: Lang.t("reply.title"))

    init() {
        super.init(contentRect: NSRect(origin: .zero, size: Self.baseSize),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        isMovableByWindowBackground = true

        bg.wantsLayer = true
        bg.layer?.backgroundColor = NSColor(srgbRed: 0.984, green: 0.965, blue: 0.933, alpha: 1).cgColor
        bg.layer?.cornerRadius = 14
        bg.layer?.borderWidth = 1
        bg.layer?.borderColor = Theme.cardEdge.cgColor
        bg.frame = NSRect(origin: .zero, size: Self.baseSize)
        contentView = bg

        titleLabel.font = Theme.font(13, weight: .medium)
        titleLabel.textColor = Theme.ink
        titleLabel.frame = NSRect(x: 16, y: Self.baseSize.height - 34, width: 200, height: 20)
        bg.addSubview(titleLabel)

        field.frame = NSRect(x: 14, y: 44, width: Self.baseSize.width - 28, height: 88)
        field.wantsLayer = true
        field.layer?.cornerRadius = 9
        field.layer?.backgroundColor = NSColor(srgbRed: 1, green: 0.99, blue: 0.97, alpha: 1).cgColor
        field.layer?.borderWidth = 1
        field.layer?.borderColor = Theme.cardEdge.cgColor
        bg.addSubview(field)

        scroll.frame = NSRect(x: 0, y: 0, width: Self.baseSize.width - 28, height: 88)
        scroll.hasVerticalScroller = false
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        textView.isRichText = false
        textView.drawsBackground = false
        textView.font = Theme.font(13)
        textView.textColor = Theme.ink
        textView.textContainerInset = NSSize(width: 8, height: 8)
        textView.delegate = self
        textView.frame = NSRect(x: 0, y: 0, width: Self.baseSize.width - 28, height: 88)
        scroll.documentView = textView
        field.addSubview(scroll)

        hint.font = Theme.font(11)
        hint.textColor = Theme.cardDim
        hint.frame = NSRect(x: 16, y: 14, width: 150, height: 18)
        bg.addSubview(hint)

        send.onTap = { [weak self] in self?.submitNow() }
        send.frame = NSRect(x: Self.baseSize.width - 94, y: 10, width: 80, height: 26)
        bg.addSubview(send)
    }

    override var canBecomeKey: Bool { true }

    func open(above petFrame: NSRect, scale: CGFloat = 1.0) {
        textView.string = ""
        self.scale = min(1.9, max(1.0, scale))
        layoutAtScale()
        let size = boxSize
        var origin = NSPoint(x: petFrame.midX - size.width / 2, y: petFrame.maxY + 10)
        // 按团子所在的那块屏夹，别跑到主屏去
        let probe = NSRect(x: petFrame.midX, y: petFrame.maxY, width: 1, height: 1)
        if let scr = (NSScreen.screens.first { $0.frame.intersects(probe) } ?? NSScreen.main)?.visibleFrame {
            if origin.y + size.height > scr.maxY - 6 { origin.y = max(scr.minY + 6, petFrame.maxY + 10) }
            origin.x = min(max(origin.x, scr.minX + 8), scr.maxX - size.width - 8)
        }
        bg.frame = NSRect(origin: .zero, size: size)
        setFrame(NSRect(origin: origin, size: size), display: true)
        makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        makeFirstResponder(textView)
    }

    /// 按屏幕大小整体放大（面板固定 pt 在 4K 上会显得很小）
    private func layoutAtScale() {
        let s = scale
        boxSize = NSSize(width: Self.baseSize.width * s, height: Self.baseSize.height * s)
        bg.layer?.cornerRadius = 14 * s
        titleLabel.font = Theme.font(13 * s, weight: .medium)
        titleLabel.frame = NSRect(x: 16 * s, y: boxSize.height - 34 * s, width: 200 * s, height: 20 * s)
        field.frame = NSRect(x: 14 * s, y: 44 * s, width: boxSize.width - 28 * s, height: 88 * s)
        field.layer?.cornerRadius = 9 * s
        scroll.frame = NSRect(x: 0, y: 0, width: boxSize.width - 28 * s, height: 88 * s)
        textView.font = Theme.font(13 * s)
        textView.textContainerInset = NSSize(width: 8 * s, height: 7 * s)
        textView.frame = NSRect(x: 0, y: 0, width: boxSize.width - 28 * s, height: 88 * s)
        hint.font = Theme.font(11 * s)
        hint.frame = NSRect(x: 16 * s, y: 13 * s, width: 150 * s, height: 18 * s)
        send.font = Theme.font(12 * s)
        send.frame = NSRect(x: boxSize.width - 94 * s, y: 9 * s, width: 80 * s, height: 26 * s)
    }

    func textView(_ textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if sel == #selector(NSResponder.insertNewline(_:)) {
            if NSEvent.modifierFlags.contains(.command) { submitNow(); return true }
            return false
        }
        if sel == #selector(NSResponder.cancelOperation(_:)) { hide(); return true }
        return false
    }

    private func submitNow() {
        let t = textView.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { NSSound.beep(); return }
        onSubmit?(t)
        hide()
    }

    func hide() {
        orderOut(nil)
        onCancel?()
    }
}
