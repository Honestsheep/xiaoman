import AppKit
import CoreGraphics

// 颜色与基础绘制：全部来自 Godot 版的 pet.gd，数值一比一照搬
enum Theme {
    static var body      = NSColor(srgbRed: 0.976, green: 0.914, blue: 0.831, alpha: 1) // #f9e9d4
    static var bodyShade = NSColor(srgbRed: 0.941, green: 0.843, blue: 0.729, alpha: 1) // #f0d7ba
    static var bodyEdge  = NSColor(srgbRed: 0.867, green: 0.733, blue: 0.600, alpha: 1) // #ddbb99
    static var leaf      = NSColor(srgbRed: 0.506, green: 0.737, blue: 0.467, alpha: 1) // #81bc77
    static var leafDark  = NSColor(srgbRed: 0.373, green: 0.612, blue: 0.345, alpha: 1) // #5f9c58
    static var ink       = NSColor(srgbRed: 0.204, green: 0.176, blue: 0.153, alpha: 1) // #342d27
    static var cheek     = NSColor(srgbRed: 0.945, green: 0.769, blue: 0.678, alpha: 1) // #f1c4ad

    // 气泡：Godot 里 BUBBLE_BG = (1,0.98,0.95,0.95)，字色 #3b332c
    static var bubbleBG   = NSColor(srgbRed: 1.0, green: 0.98, blue: 0.95, alpha: 0.96)
    static var bubbleEdge = NSColor(srgbRed: 0.80, green: 0.70, blue: 0.58, alpha: 0.35)

    // 卡片：Godot 里 CARD_BG=(0.984,0.965,0.933,0.965)，CARD_DIM=#9a8b7a
    static var cardBG   = NSColor(srgbRed: 0.984, green: 0.965, blue: 0.933, alpha: 0.97)
    static var cardEdge = NSColor(srgbRed: 0.85, green: 0.77, blue: 0.66, alpha: 0.35)
    static var cardDim  = NSColor(srgbRed: 0.604, green: 0.545, blue: 0.478, alpha: 1)

    // 设置面板的小药丸按钮
    static var pillOn  = NSColor(srgbRed: 0.867, green: 0.706, blue: 0.545, alpha: 1)
    static var pillOff = NSColor(srgbRed: 0.941, green: 0.914, blue: 0.871, alpha: 1)

    static func font(_ size: CGFloat) -> NSFont {
        NSFont(name: "PingFang SC", size: size) ?? NSFont.systemFont(ofSize: size)
    }

    static func font(_ size: CGFloat, weight: NSFont.Weight) -> NSFont {
        let w: String = weight == .medium ? "PingFangSC-Medium" : "PingFangSC-Regular"
        return NSFont(name: w, size: size) ?? NSFont.systemFont(ofSize: size, weight: weight)
    }
}

extension CGContext {
    func fillCircle(_ c: CGPoint, _ r: CGFloat, _ color: NSColor) {
        setFillColor(color.cgColor)
        fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }

    /// 椭圆：以 c 为中心，rx/ry 为半径，可旋转（对应 Godot 的 set_transform + circle）
    func fillEllipse(_ c: CGPoint, _ rx: CGFloat, _ ry: CGFloat, rot: CGFloat = 0, _ color: NSColor,
                     scaleX: CGFloat = 1, scaleY: CGFloat = 1) {
        saveGState()
        translateBy(x: c.x, y: c.y)
        if rot != 0 { rotate(by: rot) }
        scaleBy(x: rx / 10, y: ry / 10)
        setFillColor(color.cgColor)
        fillEllipse(in: CGRect(x: -10, y: -10, width: 20, height: 20))
        restoreGState()
    }

    func fillPoly(_ pts: [CGPoint], _ color: NSColor) {
        guard pts.count > 2 else { return }
        let p = CGMutablePath()
        p.addLines(between: pts)
        p.closeSubpath()
        setFillColor(color.cgColor)
        addPath(p)
        fillPath()
    }

    func strokeLine(_ a: CGPoint, _ b: CGPoint, _ w: CGFloat, _ color: NSColor) {
        let p = CGMutablePath()
        p.move(to: a)
        p.addLine(to: b)
        setStrokeColor(color.cgColor)
        setLineWidth(w)
        setLineCap(.round)
        addPath(p)
        strokePath()
    }

    /// 圆弧：角度坐标系与 Godot 一致（y 向下为正），flipped 的 NSView 里数值可以直接照抄
    func strokeArc(_ c: CGPoint, _ r: CGFloat, _ a0: CGFloat, _ a1: CGFloat, _ w: CGFloat, _ color: NSColor) {
        let p = CGMutablePath()
        p.addArc(center: c, radius: r, startAngle: a0, endAngle: a1, clockwise: false)
        setStrokeColor(color.cgColor)
        setLineWidth(w)
        setLineCap(.round)
        addPath(p)
        strokePath()
    }
}

let PI = CGFloat(Double.pi)
