import AppKit

/// 团子本体：Core Graphics 手绘，坐标与 pet.gd 的 _draw 一一对应。
/// 视窗内的原点：地面在 groundY，身体中心在 (w/2, groundY - 30 + bob)
final class PetView: NSView {

    static let canvasW: CGFloat = 170
    static let canvasH: CGFloat = 200
    static let groundY: CGFloat = 172

    var expr: String = "calm"
    var exprHold: Double = 0
    var bobT: Double = 0
    var blink: Double = 0
    var blinkT: Double = 3
    var bounce: Double = 0
    var sleeping: Bool = false
    var uiScale: CGFloat = 1.0
    /// 团子整体缩放（相对画布坐标）。调小一点，屏幕上更秀气
    static let artScale: CGFloat = 0.6
    var drawScale: CGFloat { uiScale * Self.artScale }
    var skin: Skin = .default
    var badge: Int = 0

    private var timer: Timer?
    private var lastFrameAt = Date()
    private var currentFPS: Double = 0
    private var lastDrawnBob: CGFloat = -99

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = .clear
    }
    required init?(coder: NSCoder) { fatalError() }

    // MARK: - 鼠标悬停

    private var hoverArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let old = hoverArea { removeTrackingArea(old) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        (NSApp.delegate as? AppDelegate)?.controller?.onHover()
    }

    func start() {
        currentFPS = 0
        ensureTimer(8)
    }

    /// 只有需要细腻动画的时候才跑 30fps，平时 10fps，心跳本身也省下来
    private func ensureTimer(_ fps: Double) {
        guard fps != currentFPS else { return }
        currentFPS = fps
        timer?.invalidate()
        let t = Timer(timeInterval: 1.0 / fps, repeats: true) { [weak self] _ in self?.onTimer() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        lastFrameAt = Date()
    }

    /// 没人看（切了 Space、被窗口盖住、锁屏）就一帧都不画
    private func onTimer() {
        let now = Date()
        let dt = min(0.1, now.timeIntervalSince(lastFrameAt))
        lastFrameAt = now
        if let w = window, !w.occlusionState.contains(.visible) { return }
        let busy = bounce > 0 || exprHold > 0 || blink > 0
        ensureTimer(busy ? 30 : 8)
        tick(dt)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func tick(_ dt: Double) {
        bobT += dt
        if exprHold > 0 {
            exprHold -= dt
            if exprHold <= 0 { expr = "calm" }
        }
        if bounce > 0 { bounce = max(0, bounce - dt * 2.6) }

        blinkT -= dt
        if blinkT <= 0 {
            blink = 1.0
            blinkT = Double.random(in: 2.0...6.0)
        }
        blink = max(0, blink - dt * 7.0)

        // 老版的呼吸是"原地蹲起"：脚不动，身子压扁一点再弹回来
        let ph = sin(bobT * 1.7)
        let sig = CGFloat(ph * 8.0)
        let busy = bounce > 0 || exprHold > 0 || blink > 0
        if busy || abs(sig - lastDrawnBob) >= 0.22 {
            lastDrawnBob = sig
            needsDisplay = true
        }
    }

    func setExpression(_ e: String, hold: Double = 0) {
        let all = ["calm", "happy", "sleepy", "shy", "sad", "curious", "look", "wink"]
        expr = all.contains(e) ? e : "calm"
        exprHold = hold
    }

    func poke() { bounce = 1.0 }

    // MARK: - 绘制

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.translateBy(x: (bounds.width - Self.canvasW * drawScale) / 2,
                        y: bounds.height - Self.canvasH * drawScale)
        ctx.scaleBy(x: drawScale, y: drawScale)

        let ph = sin(bobT * 1.7)
        let p = CGPoint(x: Self.canvasW / 2, y: Self.groundY - 30 + CGFloat(ph * 0.4))

        // 皮肤给了这个表情的图，就直接贴图（其余矢量部件跳过）
        if let img = skin.images[expr] ?? skin.images["calm"] {
            let w = skin.imageSize * 0.62, h = skin.imageSize * 0.62
            let r = CGRect(x: p.x - w / 2 + skin.imageShift.x, y: Self.groundY - h + skin.imageShift.y,
                           width: w, height: h)
            ctx.saveGState()
            ctx.translateBy(x: r.midX, y: r.midY)
            ctx.scaleBy(x: 1, y: -1)
            img.draw(in: CGRect(x: -r.width / 2, y: -r.height / 2, width: r.width, height: r.height),
                     from: .zero, operation: .sourceOver, fraction: 1)
            ctx.restoreGState()
            ctx.restoreGState()
            return
        }

        // 影子
        ctx.fillEllipse(CGPoint(x: Self.canvasW / 2, y: Self.groundY + 1), 30, 7.2, NSColor(white: 0, alpha: 0.14))

        if badge > 0 {
            let bx = Self.canvasW / 2 + 26, by = Self.groundY - 84
            ctx.fillCircle(CGPoint(x: bx, y: by), 7, NSColor(srgbRed: 0.87, green: 0.53, blue: 0.46, alpha: 1))
            let attrs: [NSAttributedString.Key: Any] = [
                .font: Theme.font(8), .foregroundColor: NSColor.white,
            ]
            let t = "\(min(badge, 9))" as NSString
            let sz = t.size(withAttributes: attrs)
            t.draw(at: CGPoint(x: bx - sz.width / 2, y: by - sz.height / 2), withAttributes: attrs)
        }

        // 蹲起：以脚下为锚点做纵向压缩，脚踩的地方不动
        let anchorY = Self.groundY + 1.4
        ctx.saveGState()
        ctx.translateBy(x: p.x, y: anchorY)
        ctx.scaleBy(x: CGFloat(1.0 - ph * 0.008), y: CGFloat(1.0 + ph * 0.020))
        ctx.translateBy(x: -p.x, y: -anchorY)

        drawFeet(ctx, p)
        drawTail(ctx, p)
        drawBody(ctx, p)
        drawHeadwear(ctx, p)
        if skin.ears == "none" && skin.hair == "none" { drawLeaf(ctx, p) }
        drawCheeks(ctx, p)
        if skin.ears == "cat" { drawWhiskers(ctx, p) }
        drawEyes(ctx, p)
        drawMouth(ctx, p)
        ctx.restoreGState()
        ctx.restoreGState()
    }



    private func drawFeet(_ ctx: CGContext, _ p: CGPoint) {
        for sx in [-1.0, 1.0] as [CGFloat] {
            let c = CGPoint(x: p.x + 13.0 * sx, y: p.y + 28)
            ctx.fillCircle(c, 6.4, skin.bodyEdge)
            ctx.fillCircle(c, 4.9, skin.body)
        }
    }

    private func drawBody(_ ctx: CGContext, _ p: CGPoint) {
        // 圆头：一个比宽略高一点的椭圆，顶上不再收尖
        ctx.fillEllipse(CGPoint(x: p.x, y: p.y), 30.4, 31.4, skin.bodyEdge)
        ctx.fillEllipse(CGPoint(x: p.x, y: p.y), 29.2, 30.2, skin.body)
        // 底部的柔和暗部：渐变收进去，不留硬边
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: p.x - 29.2, y: p.y - 30.2, width: 58.4, height: 60.4))
        ctx.clip()
        let cs = CGColorSpaceCreateDeviceRGB()
        let cols = [skin.bodyShade.withAlphaComponent(0).cgColor,
                    skin.bodyShade.withAlphaComponent(0.85).cgColor] as CFArray
        if let g = CGGradient(colorsSpace: cs, colors: cols, locations: [0.45, 1.0]) {
            ctx.drawLinearGradient(g,
                                   start: CGPoint(x: p.x, y: p.y - 6),
                                   end: CGPoint(x: p.x, y: p.y + 30),
                                   options: [])
        }
        ctx.restoreGState()
    }

    /// 尾巴：贴在身体后面，从两侧露一点
    private func drawTail(_ ctx: CGContext, _ p: CGPoint) {
        if skin.ears == "cat" {
            // 尾巴：从身后绕到右边，翘起一个小弯（画在身体之前，被身体压住根部）
            let tp = CGMutablePath()
            tp.move(to: CGPoint(x: p.x + 18, y: p.y + 24))
            tp.addQuadCurve(to: CGPoint(x: p.x + 31, y: p.y - 2),
                            control: CGPoint(x: p.x + 38, y: p.y + 18))
            ctx.addPath(tp)
            ctx.setStrokeColor(skin.bodyEdge.cgColor)
            ctx.setLineWidth(8.6)
            ctx.setLineCap(.round)
            ctx.strokePath()
            ctx.addPath(tp)
            ctx.setStrokeColor(skin.body.cgColor)
            ctx.setLineWidth(6.0)
            ctx.strokePath()
            // 耳朵：更宽更圆一点的三角
            for sx in [-1.0, 1.0] as [CGFloat] {
                ctx.fillPoly([CGPoint(x: p.x + 17 * sx, y: p.y - 19),
                              CGPoint(x: p.x + 27 * sx, y: p.y - 47),
                              CGPoint(x: p.x + 3 * sx, y: p.y - 27)], skin.bodyEdge)
                ctx.fillPoly([CGPoint(x: p.x + 15 * sx, y: p.y - 20),
                              CGPoint(x: p.x + 23 * sx, y: p.y - 41),
                              CGPoint(x: p.x + 6 * sx, y: p.y - 27)], skin.body)
                ctx.fillPoly([CGPoint(x: p.x + 13 * sx, y: p.y - 21),
                              CGPoint(x: p.x + 19 * sx, y: p.y - 34),
                              CGPoint(x: p.x + 9 * sx, y: p.y - 26)], skin.earIn)
            }
        } else if skin.ears == "dog" {
            for sx in [-1.0, 1.0] as [CGFloat] {
                ctx.fillEllipse(CGPoint(x: p.x + 27 * sx, y: p.y - 12), 9.3, 17.2, rot: -0.45 * sx, skin.bodyEdge)
                ctx.fillEllipse(CGPoint(x: p.x + 27 * sx, y: p.y - 12), 8.1, 14.9, rot: -0.45 * sx, skin.earIn)
            }
        }
        // 双马尾：两侧各一束短短的小辫，扎在耳朵的高度，不往天上翘
        if skin.hair == "twintail" {
            let dark = skin.hairColor.blended(withFraction: 0.22, of: .black) ?? skin.hairColor
            let light = skin.hairColor.blended(withFraction: 0.45, of: .white) ?? skin.hairColor
            for sx in [-1.0, 1.0] as [CGFloat] {
                let o: CGFloat = 1.1
                ctx.fillEllipse(CGPoint(x: p.x + 27 * sx, y: p.y + 10), 8.0 + o, 12.2 + o, rot: 0.08 * sx, dark)
                ctx.fillEllipse(CGPoint(x: p.x + 27 * sx, y: p.y + 10), 8.0, 12.2, rot: 0.08 * sx, skin.hairColor)
                ctx.fillEllipse(CGPoint(x: p.x + 24 * sx, y: p.y + 5), 2.1, 4.2, rot: 0.08 * sx, light)
            }
        } else if skin.hair == "bob" {
            // 两侧垂下来的短发发梢，藏在身体后面只露一点
            let dark = skin.hairColor.blended(withFraction: 0.18, of: .black) ?? skin.hairColor
            for sx in [-1.0, 1.0] as [CGFloat] {
                ctx.fillEllipse(CGPoint(x: p.x + 26.4 * sx, y: p.y + 5), 4.4, 11.4, dark)
                ctx.fillEllipse(CGPoint(x: p.x + 26.4 * sx, y: p.y + 4.2), 3.6, 10.2, skin.hairColor)
            }
        }
    }

    /// 头顶的发带/发箍，用身体轮廓色，细一点
    private func drawHeadwear(_ ctx: CGContext, _ p: CGPoint) {
        if skin.hair == "twintail" {
            let dark = skin.hairColor.blended(withFraction: 0.22, of: .black) ?? skin.hairColor
            // 刘海：额头上一小片弧，不是一整圈头箍
            ctx.strokeArc(CGPoint(x: p.x, y: p.y), 21.0, PI * 1.33, PI * 1.67, 4.4, skin.hairColor)
            ctx.strokeArc(CGPoint(x: p.x, y: p.y), 23.4, PI * 1.33, PI * 1.67, 1.4, dark)
            // 两个小蝴蝶结，扎在辫根
            for sx in [-1.0, 1.0] as [CGFloat] {
                let c = CGPoint(x: p.x + 25 * sx, y: p.y - 1)
                ctx.fillPoly([CGPoint(x: c.x, y: c.y),
                              CGPoint(x: c.x + 6 * sx, y: c.y - 4.5),
                              CGPoint(x: c.x + 6 * sx, y: c.y + 4.5)], skin.earIn)
                ctx.fillPoly([CGPoint(x: c.x, y: c.y),
                              CGPoint(x: c.x - 4 * sx, y: c.y - 4),
                              CGPoint(x: c.x - 4 * sx, y: c.y + 4)], skin.earIn)
                ctx.fillCircle(c, 1.5, skin.earIn.blended(withFraction: 0.25, of: .black) ?? skin.earIn)
            }
        } else if skin.hair == "bob" {
            let dark = skin.hairColor.blended(withFraction: 0.18, of: .black) ?? skin.hairColor
            let light = skin.hairColor.blended(withFraction: 0.42, of: .white) ?? skin.hairColor
            // 一顶盖住额头的短发：两侧太阳穴起弧，刘海是一道小波浪，眼睛露在外面
            let r: CGFloat = 30.5
            let a0 = PI * 1.083, a1 = PI * 1.917
            let leftEnd = CGPoint(x: p.x + r * cos(a0), y: p.y + r * sin(a0))
            let rightEnd = CGPoint(x: p.x + r * cos(a1), y: p.y + r * sin(a1))
            let fr = rightEnd.y
            let path = CGMutablePath()
            path.addArc(center: p, radius: r, startAngle: a0, endAngle: a1, clockwise: false)
            path.addQuadCurve(to: CGPoint(x: p.x + 18, y: fr + 0.4), control: CGPoint(x: p.x + 23.0, y: fr + 3.0))
            path.addQuadCurve(to: CGPoint(x: p.x + 9, y: fr - 2.8), control: CGPoint(x: p.x + 13.5, y: fr - 1.0))
            path.addQuadCurve(to: CGPoint(x: p.x, y: fr + 0.2), control: CGPoint(x: p.x + 4.5, y: fr + 2.0))
            path.addQuadCurve(to: CGPoint(x: p.x - 9, y: fr - 2.8), control: CGPoint(x: p.x - 4.5, y: fr + 2.0))
            path.addQuadCurve(to: CGPoint(x: p.x - 18, y: fr + 0.4), control: CGPoint(x: p.x - 13.5, y: fr - 1.0))
            path.addQuadCurve(to: leftEnd, control: CGPoint(x: p.x - 23.0, y: fr + 3.0))
            ctx.addPath(path)
            ctx.setFillColor(skin.hairColor.cgColor)
            ctx.fillPath()
            ctx.addPath(path)
            ctx.setStrokeColor(dark.cgColor)
            ctx.setLineWidth(1.0)
            ctx.strokePath()
            // 一点高光
            ctx.strokeArc(CGPoint(x: p.x, y: p.y), 24.0, PI * 1.18, PI * 1.42, 2.6, light)
        }
    }

    private func drawLeaf(_ ctx: CGContext, _ p: CGPoint) {
        // 叶柄从小尖里长出来，斜向右上；叶根正好接在叶柄顶端
        ctx.strokeLine(CGPoint(x: p.x + 0.2, y: p.y - 29.0), CGPoint(x: p.x + 1.6, y: p.y - 32.5), 2.4, skin.leafDark)
        ctx.fillEllipse(CGPoint(x: p.x + 8.8, y: p.y - 38.6), 12.6, 6.7, rot: -0.78, skin.leafDark)
        ctx.fillEllipse(CGPoint(x: p.x + 8.3, y: p.y - 39.0), 11.2, 5.7, rot: -0.78, skin.leaf)
    }

    private func drawCheeks(_ ctx: CGContext, _ p: CGPoint) {
        let base = skin.cheekAlpha
        let a: CGFloat = expr == "shy" ? min(1, base + 0.35) : (expr == "happy" ? base + 0.1 : base)
        let c = skin.cheek.withAlphaComponent(a)
        ctx.fillCircle(CGPoint(x: p.x - 15, y: p.y + 11), 5.7, c)
        ctx.fillCircle(CGPoint(x: p.x + 15, y: p.y + 11), 5.7, c)
    }

    /// 猫才有的两对小胡须
    private func drawWhiskers(_ ctx: CGContext, _ p: CGPoint) {
        // 深色身体用浅胡须，浅色身体用深胡须
        let dark = skin.ink.blended(withFraction: 0.55, of: .white) ?? skin.ink
        let c = dark.withAlphaComponent(0.5)
        for sx in [-1.0, 1.0] as [CGFloat] {
            ctx.strokeLine(CGPoint(x: p.x + 21 * sx, y: p.y + 5), CGPoint(x: p.x + 29 * sx, y: p.y + 3.5), 1.0, c)
            ctx.strokeLine(CGPoint(x: p.x + 21 * sx, y: p.y + 10), CGPoint(x: p.x + 29 * sx, y: p.y + 11.5), 1.0, c)
        }
    }

    private func drawEyes(_ ctx: CGContext, _ p: CGPoint) {
        let e = sleeping ? "sleepy" : expr
        let lx = p.x - 9.6, rx = p.x + 9.6, ey = p.y + 3.5
        let white = NSColor(white: 1, alpha: 0.9)

        switch e {
        case "happy":
            ctx.strokeArc(CGPoint(x: lx, y: ey + 2), 5.4, PI * 1.08, PI * 1.92, 2.0, skin.ink)
            ctx.strokeArc(CGPoint(x: rx, y: ey + 2), 5.4, PI * 1.08, PI * 1.92, 2.0, skin.ink)
        case "sleepy", "wink":
            ctx.strokeArc(CGPoint(x: lx, y: ey - 1), 4.6, PI * 0.12, PI * 0.88, 1.7, skin.ink)
            ctx.strokeArc(CGPoint(x: rx, y: ey - 1), 4.6, PI * 0.12, PI * 0.88, 1.7, skin.ink)
            if e == "wink" {
                ctx.fillCircle(CGPoint(x: lx, y: ey), 4, skin.ink)
                ctx.fillCircle(CGPoint(x: lx - 0.6, y: ey + 1.6), 1.8, white)
            }
        case "sad":
            ctx.fillEllipse(CGPoint(x: lx, y: ey + 1), 4.2, 3.0, skin.ink)
            ctx.fillEllipse(CGPoint(x: rx, y: ey + 1), 4.2, 3.0, skin.ink)
            ctx.strokeLine(CGPoint(x: lx - 5, y: ey - 5), CGPoint(x: lx + 4, y: ey - 8.5), 1.5, skin.ink)
            ctx.strokeLine(CGPoint(x: rx + 5, y: ey - 5), CGPoint(x: rx - 4, y: ey - 8.5), 1.5, skin.ink)
        case "curious":
            ctx.fillCircle(CGPoint(x: lx, y: ey), 4.8, skin.ink)
            ctx.fillCircle(CGPoint(x: rx, y: ey - 0.5), 4.2, skin.ink)
            ctx.fillCircle(CGPoint(x: lx, y: ey), 1.7, white)
            ctx.fillCircle(CGPoint(x: rx, y: ey - 0.5), 1.5, white)
        case "shy":
            ctx.fillCircle(CGPoint(x: lx, y: ey), 4.0, skin.ink)
            ctx.fillCircle(CGPoint(x: rx, y: ey), 4.0, skin.ink)
            ctx.fillCircle(CGPoint(x: lx - 0.8, y: ey + 1.6), 1.5, NSColor(white: 1, alpha: 0.85))
            ctx.fillCircle(CGPoint(x: rx - 0.8, y: ey + 1.6), 1.5, NSColor(white: 1, alpha: 0.85))
        case "look":
            ctx.fillEllipse(CGPoint(x: lx, y: ey), 4.2, 2.6, skin.ink)
            ctx.fillEllipse(CGPoint(x: rx, y: ey), 4.2, 2.6, skin.ink)
            ctx.fillCircle(CGPoint(x: lx + 2.8, y: ey + 0.4), 1.4, NSColor(white: 1, alpha: 0.8))
            ctx.fillCircle(CGPoint(x: rx + 2.8, y: ey + 0.4), 1.4, NSColor(white: 1, alpha: 0.8))
            ctx.strokeLine(CGPoint(x: lx - 5, y: ey - 3.4), CGPoint(x: lx + 5, y: ey - 3.4), 1.2, skin.ink)
            ctx.strokeLine(CGPoint(x: rx - 5, y: ey - 3.4), CGPoint(x: rx + 5, y: ey - 3.4), 1.2, skin.ink)
        default:
            if blink > 0.6 {
                ctx.strokeArc(CGPoint(x: lx, y: ey + 1), 5.0, PI * 1.12, PI * 1.88, 1.9, skin.ink)
                ctx.strokeArc(CGPoint(x: rx, y: ey + 1), 5.0, PI * 1.12, PI * 1.88, 1.9, skin.ink)
            } else {
                let sy = max(0.18, CGFloat(1.0 - blink))
                ctx.fillEllipse(CGPoint(x: lx, y: ey), 4.5, 5.0 * sy, skin.ink)
                ctx.fillEllipse(CGPoint(x: rx, y: ey), 4.5, 5.0 * sy, skin.ink)
                ctx.fillCircle(CGPoint(x: lx - 0.6, y: ey + 1.6), 1.8, white)
                ctx.fillCircle(CGPoint(x: rx - 0.6, y: ey + 1.6), 1.8, white)
            }
        }
    }

    private func drawMouth(_ ctx: CGContext, _ p: CGPoint) {
        let e = sleeping ? "sleepy" : expr
        let my = p.y + 16
        switch e {
        case "happy":
            ctx.strokeArc(CGPoint(x: p.x, y: my - 1), 5.6, PI * 0.14, PI * 0.86, 1.6, skin.ink)
        case "sad":
            ctx.strokeArc(CGPoint(x: p.x, y: my + 4), 5.0, PI * 1.18, PI * 1.82, 1.5, skin.ink)
        case "sleepy":
            ctx.strokeArc(CGPoint(x: p.x, y: my), 2.6, 0, 2 * PI, 1.4, skin.ink)
        case "curious":
            ctx.strokeArc(CGPoint(x: p.x + 1, y: my), 2.2, 0, 2 * PI, 1.4, skin.ink)
        case "shy":
            ctx.strokeLine(CGPoint(x: p.x - 3.5, y: my), CGPoint(x: p.x + 3.5, y: my),
                           1.4, skin.ink.withAlphaComponent(0.7))
        case "look":
            ctx.strokeLine(CGPoint(x: p.x - 2.5, y: my), CGPoint(x: p.x + 3.2, y: my + 0.6),
                           1.3, skin.ink.withAlphaComponent(0.6))
        default:
            ctx.strokeArc(CGPoint(x: p.x, y: my - 1.8), 4.8, PI * 0.22, PI * 0.78, 1.3, skin.ink.withAlphaComponent(0.85))
        }
    }

    /// 画面里"头顶"在屏幕上的位置：气泡、卡片、设置都贴这里，不用窗口边框
    func headAnchor() -> NSRect {
        guard let w = window else { return .zero }
        let topCanvas: CGFloat
        if !skin.images.isEmpty {
            topCanvas = Self.groundY - skin.imageSize * 0.62 + skin.imageShift.y
        } else {
            topCanvas = Self.groundY - 82
        }
        let s = drawScale
        let y = w.frame.maxY - topCanvas * s
        return NSRect(x: w.frame.midX - 1, y: 0, width: 2, height: max(0, y))
    }

    // MARK: - 点击 / 拖动

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var dragStartMouse: NSPoint = .zero
    private var dragStartOrigin: NSPoint = .zero
    private var draggedFar = false

    override func mouseDown(with event: NSEvent) {
        draggedFar = false
        dragStartMouse = NSEvent.mouseLocation
        dragStartOrigin = window?.frame.origin ?? .zero
    }

    override func mouseDragged(with event: NSEvent) {
        let now = NSEvent.mouseLocation
        let dx = now.x - dragStartMouse.x
        let dy = now.y - dragStartMouse.y
        if abs(dx) > 2 || abs(dy) > 2 { draggedFar = true }
        window?.setFrameOrigin(NSPoint(x: dragStartOrigin.x + dx, y: dragStartOrigin.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        if !draggedFar {
            poke()
            (NSApp.delegate as? AppDelegate)?.controller?.tapPet()
        } else {
            (NSApp.delegate as? AppDelegate)?.controller?.rememberPosition()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        (NSApp.delegate as? AppDelegate)?.controller?.showMenu(for: event, in: self)
    }
}
