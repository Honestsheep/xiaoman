import AppKit

/// 对话框：独立的无边框小窗，不吃鼠标，浮在团子头顶正上方
final class BubbleWindow: NSPanel {

    private let label = BubbleView()
    /// 点气泡时干什么（现在用来直接翻开日记）
    var onClick: (() -> Void)?
    private var hideTimer: Timer?

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 240, height: 44),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        ignoresMouseEvents = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        label.onClick = { [weak self] in self?.onClick?() }
        contentView = label
        alphaValue = 0
    }

    func show(_ text: String, above petFrame: NSRect, seconds: Double = 6) {
        hideTimer?.invalidate()
        let size = BubbleView.measure(text)
        let origin = clamped(x: petFrame.midX - size.width / 2,
                             y: petFrame.maxY + 6, size: size)
        setFrame(NSRect(origin: origin, size: size), display: true)
        label.text = text
        label.needsDisplay = true
        orderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            animator().alphaValue = 1
        }
        hideTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            self?.hide()
        }
    }

    func redraw() { label.needsDisplay = true }

    /// 团子被拖走时，气泡跟着挪，不留在原地
    func follow(above petFrame: NSRect) {
        guard isVisible else { return }
        setFrameOrigin(clamped(x: petFrame.midX - frame.width / 2, y: petFrame.maxY + 6, size: frame.size))
    }

    /// 贴着屏幕边时别把气泡挤出屏幕
    private func clamped(x: CGFloat, y: CGFloat, size: NSSize) -> NSPoint {
        let probe = NSRect(x: x, y: y, width: size.width, height: size.height)
        let sr = (NSScreen.screens.first { $0.frame.intersects(probe) } ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let minX = sr.minX + 4, maxX = max(minX, sr.maxX - size.width - 4)
        let minY = sr.minY + 4, maxY = max(minY, sr.maxY - size.height - 4)
        return NSPoint(x: min(max(x, minX), maxX), y: min(max(y, minY), maxY))
    }

    func hide() {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.25
            self.animator().alphaValue = 0
        }, completionHandler: {
            self.orderOut(nil)
        })
    }
}

final class BubbleView: NSView {
    static var bgAlpha: CGFloat = 1.0
    var onClick: (() -> Void)?

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }
    var text: String = "" { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }

    /// 按文字自动算大小，最大宽度 260
    static func measure(_ s: String) -> NSSize {
        let para = NSMutableParagraphStyle()
        para.lineSpacing = 3
        let attrs: [NSAttributedString.Key: Any] = [
            .font: Theme.font(15 * DiaryStore.shared.fontScale),
            .paragraphStyle: para,
        ]
        let maxW: CGFloat = 250
        let r = (s as NSString).boundingRect(with: NSSize(width: maxW, height: 2000),
                                            options: [.usesLineFragmentOrigin, .usesFontLeading],
                                            attributes: attrs)
        let w = min(maxW, ceil(r.width) + 4) + 28
        let h = ceil(r.height) + 22
        return NSSize(width: max(w, 60), height: h)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let r = bounds.insetBy(dx: 2, dy: 2)
        let path = CGPath(roundedRect: r, cornerWidth: 12, cornerHeight: 12, transform: nil)
        ctx.setFillColor(Theme.bubbleBG.withAlphaComponent(BubbleView.bgAlpha).cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.setStrokeColor(Theme.bubbleEdge.cgColor)
        ctx.setLineWidth(1)
        ctx.addPath(path)
        ctx.strokePath()

        let para = NSMutableParagraphStyle()
        para.lineSpacing = 3
        let attrs: [NSAttributedString.Key: Any] = [
            .font: Theme.font(15 * DiaryStore.shared.fontScale),
            .foregroundColor: Theme.ink,
            .paragraphStyle: para,
        ]
        (text as NSString).draw(with: NSRect(x: 14, y: 11, width: bounds.width - 28, height: bounds.height - 22),
                                options: [.usesLineFragmentOrigin, .usesFontLeading],
                                attributes: attrs)
    }
}
