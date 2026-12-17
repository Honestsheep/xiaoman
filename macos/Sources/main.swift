import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: PetController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let c = PetController()
        controller = c
        c.boot()
        let args = CommandLine.arguments
        if args.contains("--open=settings") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { c.openSettings() } }
        if args.contains("--open=card") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { c.openCard() } }
        if args.contains("--open=reply") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { c.openReply() } }
        // 调试图：启动就说一句，用来验气泡位置
        if let nd = args.first(where: { $0.hasPrefix("--nudge=") }), let dx = Double(nd.dropFirst(8)) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { c.testNudge(CGFloat(dx)) }
        }
        // 调试：模拟连点
        if let tp = args.first(where: { $0.hasPrefix("--tap=") }), let n = Int(tp.dropFirst(6)) {
            for i in 0..<n {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2 + Double(i) * 0.25) { c.tapPet() }
            }
        }
        if args.contains("--fact") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { c.testFactEntry() }
        }
        if args.contains("--three-min") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { c.testAgeSession() }
        }
        if let sp = args.first(where: { $0.hasPrefix("--speak=") }) {
            let t = String(sp.dropFirst(8))
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { c.testSpeak(t) }
        }
        if let l = args.first(where: { $0.hasPrefix("--letter=") }) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { c.sendLetterForTest(String(l.dropFirst(9))) }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.willTerminate()
    }
}

// MARK: - 截图模式：把团子渲染成 PNG，用来核对和 Godot 版是否长得一样
func renderShot(_ path: String, expr: String) {
    let v = PetView(frame: NSRect(x: 0, y: 0, width: PetView.canvasW, height: PetView.canvasH))
    v.expr = expr
    v.skin = SkinStore.current() ?? .default
    let scale: CGFloat = 2
    let w = Int(PetView.canvasW * scale), h = Int(PetView.canvasH * scale)
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h,
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                     isPlanar: false, colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0) else { return }
    rep.size = NSSize(width: PetView.canvasW, height: PetView.canvasH)
    guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    // rep.size 已把上下文缩放到 2x，这里只补 flipped 视图需要的翻转
    ctx.cgContext.translateBy(x: 0, y: PetView.canvasH)
    ctx.cgContext.scaleBy(x: 1, y: -1)
    v.draw(v.bounds)
    NSGraphicsContext.restoreGraphicsState()
    if let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: path))
        print("[shot] saved \(path) \(w)x\(h)")
    }
}

/// 截图模式：把日记卡片离屏渲染成 PNG，用来核对中英文排版有没有溢出
func renderCardShot(_ path: String, header: String, body: String, hint: String) {
    let size = CardView.measure(header: header, body: body, hint: hint)
    let v = CardView(frame: NSRect(origin: .zero, size: size))
    v.header = header
    v.body = body
    v.hint = hint
    let scale: CGFloat = 2
    let w = Int(size.width * scale), h = Int(size.height * scale)
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h,
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                     isPlanar: false, colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0) else { return }
    rep.size = size
    guard let raw = NSGraphicsContext(bitmapImageRep: rep) else { return }
    NSGraphicsContext.saveGraphicsState()
    // CardView 是 flipped 视图：既要翻 CTM，也要让 AppKit 知道这是 y 向下的上下文，
    // 否则文字会被镜像（只翻 CTM 不告诉 AppKit，字形就是倒的）
    let ctx = NSGraphicsContext(cgContext: raw.cgContext, flipped: true)
    NSGraphicsContext.current = ctx
    ctx.cgContext.translateBy(x: 0, y: size.height)
    ctx.cgContext.scaleBy(x: 1, y: -1)
    v.draw(v.bounds)
    NSGraphicsContext.restoreGraphicsState()
    if let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: path))
        print("[card] saved \(path) \(w)x\(h)")
    }
}

let args = CommandLine.arguments
if let a = args.first(where: { $0.hasPrefix("--shot=") }) {
    let exprArg = args.first(where: { $0.hasPrefix("--expr=") }).map { String($0.dropFirst(7)) } ?? "calm"
    renderShot(String(a.dropFirst(7)), expr: exprArg)
    exit(0)
}

if let c = args.first(where: { $0.hasPrefix("--cardshot=") }) {
    Story.load()   // 先把文案读进来，卡片里的界面词才有翻译
    let header = args.first(where: { $0.hasPrefix("--header=") }).map { String($0.dropFirst(9)) } ?? ""
    let body = args.first(where: { $0.hasPrefix("--body=") }).map { String($0.dropFirst(7)) } ?? ""
    let hint = args.first(where: { $0.hasPrefix("--hint=") }).map { String($0.dropFirst(7)) } ?? ""
    renderCardShot(String(c.dropFirst(11)), header: header, body: body, hint: hint)
    exit(0)
}

if let b = args.first(where: { $0.hasPrefix("--bubbleshot=") }) {
    let text = args.first(where: { $0.hasPrefix("--text=") }).map { String($0.dropFirst(7)) }
        ?? "你敲键盘的声音很密。我把它当成下雨，听着听着就困了。"
    BubbleView.bgAlpha = DiaryStore.shared.bubbleAlpha
    let size = BubbleView.measure(text)
    let w = Int(size.width), h = Int(size.height)
    if let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w * 2, pixelsHigh: h * 2,
                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                  isPlanar: false, colorSpaceName: .deviceRGB,
                                  bytesPerRow: 0, bitsPerPixel: 0) {
        rep.size = size
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = ctx
            let v = BubbleView(frame: NSRect(origin: .zero, size: size))
            v.text = text
            v.draw(v.bounds)
            NSGraphicsContext.restoreGraphicsState()
            if let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: String(b.dropFirst(13))))
                print("[bubble] saved \(String(b.dropFirst(13))) \(w)x\(h)")
            }
        }
    }
    exit(0)
}

// 单实例：已经有小满在跑就不再开第二个
func takeLock() -> Bool {
    let dir = Paths.appSupport
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let path = dir.appendingPathComponent(".running").path
    let fd = open(path, O_CREAT | O_RDWR, 0o644)
    if fd < 0 { return true }
    if flock(fd, LOCK_EX | LOCK_NB) != 0 { return false }
    return true
}

Paths.migrateIfNeeded()

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
if ProcessInfo.processInfo.environment["XM_NOLOCK"] != "1", !takeLock() { exit(0) }
app.run()
