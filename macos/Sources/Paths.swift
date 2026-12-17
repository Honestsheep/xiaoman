import Foundation

/// 应用名收成「小满」之后，用户数据的两个根目录也跟着改。
/// 老版本（叫「小满的日记」）留下的目录，第一次启动时原地搬过来，旧日记不丢。
enum Paths {
    static let appName = "小满"
    static let legacyAppName = "小满的日记"

    /// 测试用：XM_HOME=/tmp/xmtest 把两个根目录整体挪到别处，不碰真实存档
    static var home: URL {
        let p = ProcessInfo.processInfo.environment["XM_HOME"] ?? ""
        return p.isEmpty ? FileManager.default.homeDirectoryForCurrentUser
                         : URL(fileURLWithPath: p)
    }

    static var appSupport: URL {
        home.appendingPathComponent("Library/Application Support/\(appName)")
    }

    static var legacyUserRoot: URL {
        home.appendingPathComponent("Documents/\(legacyAppName)")
    }

    static var userRoot: URL {
        home.appendingPathComponent("Documents/\(appName)")
    }

    /// 把 小满的日记 的两个目录搬到 小满 下。新目录已存在就不动，避免覆盖。
    static func migrateIfNeeded() {
        let fm = FileManager.default
        let home = Self.home
        let pairs: [(URL, URL)] = [
            (home.appendingPathComponent("Library/Application Support/\(legacyAppName)"), appSupport),
            (home.appendingPathComponent("Documents/\(legacyAppName)"), userRoot),
        ]
        for (old, new) in pairs {
            guard fm.fileExists(atPath: old.path) else { continue }
            if fm.fileExists(atPath: new.path) { continue }
            try? fm.createDirectory(at: new.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.moveItem(at: old, to: new)
        }
    }
}
