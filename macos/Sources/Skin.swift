import AppKit

func hexColor(_ s: String?, _ fallback: NSColor) -> NSColor {
    guard var h = s else { return fallback }
    h = h.trimmingCharacters(in: .whitespaces)
    if h.hasPrefix("#") { h.removeFirst() }
    if h.count == 6, let v = UInt32(h, radix: 16) {
        return NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255,
                       green: CGFloat((v >> 8) & 0xFF) / 255,
                       blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
    if h.count == 8, let v = UInt32(h, radix: 16) {
        return NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255,
                       green: CGFloat((v >> 8) & 0xFF) / 255,
                       blue: CGFloat(v & 0xFF) / 255, alpha: CGFloat(v & 0xFF) / 255)
    }
    return fallback
}

/// 一个皮肤：颜色 + 配件（猫耳/狗耳/双马尾）+ 可选的表情贴图
struct Skin {
    var name = "默认"
    var dir: URL?
    var body = Theme.body
    var bodyShade = Theme.bodyShade
    var bodyEdge = Theme.bodyEdge
    var leaf = Theme.leaf
    var leafDark = Theme.leafDark
    var ink = Theme.ink
    var cheek = Theme.cheek
    var cheekAlpha: CGFloat = 0.5
    var ears = "none"
    var tail = "none"
    var hair = "none"
    var earIn = NSColor(srgbRed: 0.96, green: 0.78, blue: 0.74, alpha: 1)
    var hairColor = NSColor(srgbRed: 0.45, green: 0.78, blue: 0.76, alpha: 1)
    var imageSize: CGFloat = 220
    var imageShift = CGPoint(x: 0, y: 20)
    var images: [String: NSImage] = [:]

    static let `default` = Skin()

    static func load(from dir: URL) -> Skin? {
        let json = dir.appendingPathComponent("skin.json")
        guard let data = try? Data(contentsOf: json),
              let d = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var s = Skin()
        s.dir = dir
        s.name = (d["name"] as? String) ?? dir.lastPathComponent
        s.body = hexColor(d["body"] as? String, s.body)
        s.bodyShade = hexColor(d["body_shade"] as? String, s.bodyShade)
        s.bodyEdge = hexColor(d["body_edge"] as? String, s.bodyEdge)
        s.leaf = hexColor(d["leaf"] as? String, s.leaf)
        s.leafDark = hexColor(d["leaf_dark"] as? String, s.leafDark)
        s.ink = hexColor(d["ink"] as? String, s.ink)
        s.cheek = hexColor(d["cheek"] as? String, s.cheek)
        if let a = d["cheek_alpha"] as? Double { s.cheekAlpha = CGFloat(a) }
        s.ears = (d["ears"] as? String) ?? "none"
        s.tail = (d["tail"] as? String) ?? "none"
        s.hair = (d["hair"] as? String) ?? "none"
        s.earIn = hexColor(d["ear_color"] as? String, s.earIn)
        s.hairColor = hexColor(d["hair_color"] as? String, s.hairColor)
        if let n = d["image_size"] as? Double { s.imageSize = CGFloat(n) }
        if let sh = d["image_shift"] as? [Double], sh.count >= 2 {
            s.imageShift = CGPoint(x: sh[0], y: sh[1])
        }
        if let im = d["images"] as? [String: String] {
            for (k, f) in im {
                let u = dir.appendingPathComponent(f)
                if let img = NSImage(contentsOf: u) { s.images[k] = img }
            }
        }
        return s
    }
}

enum SkinStore {
    static func root() -> URL {
        if let p = ProcessInfo.processInfo.environment["XM_ROOT"], !p.isEmpty {
            return URL(fileURLWithPath: p)
        }
        // 新目录还没搬过来（比如文稿授权没给），就先继续用旧目录，别让皮肤读不到
        let fm = FileManager.default
        if !fm.fileExists(atPath: Paths.userRoot.path),
           fm.fileExists(atPath: Paths.legacyUserRoot.path) {
            return Paths.legacyUserRoot
        }
        return Paths.userRoot
    }
    static var skinRoot: URL { root().appendingPathComponent("皮肤") }

    /// 文稿没权限 / 目录为空时，至少给一个默认皮肤，别让程序看起来坏了
    static func allOrFallback() -> [Skin] {
        let list = all()
        return list.isEmpty ? [Skin.default] : list
    }

    static func all() -> [Skin] {
        var out: [Skin] = []
        let fm = FileManager.default
        let dirs = (try? fm.contentsOfDirectory(at: skinRoot, includingPropertiesForKeys: nil)) ?? []
        for d in dirs.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: d.path, isDirectory: &isDir), isDir.boolValue else { continue }
            if let s = Skin.load(from: d) { out.append(s) }
        }
        return out
    }

    static func currentDirName() -> String {
        let f = skinRoot.appendingPathComponent("当前.txt")
        guard let t = try? String(contentsOf: f, encoding: .utf8) else { return "" }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func current() -> Skin? {
        let want = currentDirName()
        guard !want.isEmpty else { return nil }
        return Skin.load(from: skinRoot.appendingPathComponent(want))
    }

    static func setCurrent(_ name: String) {
        let f = skinRoot.appendingPathComponent("当前.txt")
        try? FileManager.default.createDirectory(at: skinRoot, withIntermediateDirectories: true)
        try? name.write(to: f, atomically: true, encoding: .utf8)
    }
}
