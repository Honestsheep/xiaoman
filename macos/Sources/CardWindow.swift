import AppKit

/// 日记卡片：独立小窗，浮在团子头顶，点一下翻到下一条
final class CardWindow: NSPanel {
    private let card = CardView()
    var onClose: (() -> Void)?
    var onNext: (() -> Void)?

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 510, height: 190),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        contentView = card
        alphaValue = 0
    }

    func show(header: String, body: String, hint: String, above petFrame: NSRect) {
        let size = CardView.measure(header: header, body: body, hint: hint)
        card.header = header
        card.body = body
        card.hint = hint
        card.frame = NSRect(origin: .zero, size: size)
        var origin = NSPoint(x: petFrame.midX - size.width / 2, y: petFrame.maxY + 16)
        // 按团子所在的那块屏夹，别跑到主屏去
        let probe = NSRect(x: petFrame.midX, y: petFrame.maxY, width: 1, height: 1)
        if let screen = (NSScreen.screens.first { $0.frame.intersects(probe) } ?? NSScreen.main)?.visibleFrame {
            origin.x = min(max(origin.x, screen.minX + 10), screen.maxX - size.width - 10)
            origin.y = min(max(origin.y, screen.minY + 10), screen.maxY - size.height - 10)
        }
        setFrame(NSRect(origin: origin, size: size), display: true)
        card.needsDisplay = true
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            animator().alphaValue = 1
        }
    }

    func hide() {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2
            self.animator().alphaValue = 0
        }, completionHandler: {
            self.orderOut(nil)
            self.onClose?()
        })
    }
}

final class CardView: NSView {
    var header = ""
    var body = ""
    var hint = ""

    override var isFlipped: Bool { true }

    static func fontScale() -> CGFloat { DiaryStore.shared.fontScale }

    static func measure(header: String, body: String, hint: String) -> NSSize {
        let w: CGFloat = 510
        let bodyFont = Theme.font(15 * fontScale())
        let para = NSMutableParagraphStyle()
        para.lineSpacing = 5
        let rect = (body as NSString).boundingRect(
            with: NSSize(width: w - 64, height: 1000),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: bodyFont, .paragraphStyle: para])
        let h = min(360, max(150, ceil(rect.height) + 108))
        return NSSize(width: w, height: h)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let r = bounds.insetBy(dx: 4, dy: 4)
        let path = CGPath(roundedRect: r, cornerWidth: 14, cornerHeight: 14, transform: nil)
        ctx.setFillColor(Theme.cardBG.cgColor)
        ctx.addPath(path); ctx.fillPath()
        ctx.setStrokeColor(Theme.cardEdge.cgColor)
        ctx.setLineWidth(1); ctx.addPath(path); ctx.strokePath()

        let fs = Self.fontScale()
        // 标题
        let headAttrs: [NSAttributedString.Key: Any] = [
            .font: Theme.font(13 * fs), .foregroundColor: Theme.cardDim,
        ]
        (header as NSString).draw(at: NSPoint(x: 32, y: 22), withAttributes: headAttrs)

        // 分隔线
        ctx.setStrokeColor(Theme.cardEdge.cgColor)
        ctx.setLineWidth(0.6)
        ctx.move(to: CGPoint(x: 32, y: 46))
        ctx.addLine(to: CGPoint(x: bounds.width - 32, y: 46))
        ctx.strokePath()

        // 正文
        let para = NSMutableParagraphStyle()
        para.lineSpacing = 5
        let bodyAttrs: [NSAttributedString.Key: Any] = [
            .font: Theme.font(15 * fs), .foregroundColor: Theme.ink, .paragraphStyle: para,
        ]
        let bodyRect = NSRect(x: 32, y: 60, width: bounds.width - 64, height: bounds.height - 108)
        (body as NSString).draw(with: bodyRect,
                                options: [.usesLineFragmentOrigin, .usesFontLeading],
                                attributes: bodyAttrs)

        // 底部提示
        let hintAttrs: [NSAttributedString.Key: Any] = [
            .font: Theme.font(11.5 * fs), .foregroundColor: Theme.cardDim,
        ]
        let size = (hint as NSString).size(withAttributes: hintAttrs)
        (hint as NSString).draw(at: NSPoint(x: bounds.width - size.width - 32, y: bounds.height - 26),
                                withAttributes: hintAttrs)
    }

    override func mouseDown(with event: NSEvent) {
        (NSApp.delegate as? AppDelegate)?.controller?.advanceCard()
    }

    override func rightMouseDown(with event: NSEvent) {
        (NSApp.delegate as? AppDelegate)?.controller?.closeCard()
    }
}
