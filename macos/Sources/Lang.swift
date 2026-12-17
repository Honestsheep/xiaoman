import Foundation

/// 界面语言：跟着系统首选语言走，中文环境用中文，其余一律英文。
/// 调试时可以用环境变量强制指定，方便截图核对：
///   XM_LANG=en ./build.sh 出来的包，或 open build/小满.app --args 加 XM_LANG=en
enum Lang {
    /// "zh" 或 "en"
    static let code: String = {
        if let forced = ProcessInfo.processInfo.environment["XM_LANG"], !forced.isEmpty {
            return forced.lowercased().hasPrefix("zh") ? "zh" : "en"
        }
        // 首选语言可能是 zh-Hans-CN / en-US / ja-JP 之类
        let first = Locale.preferredLanguages.first ?? "en"
        return first.lowercased().hasPrefix("zh") ? "zh" : "en"
    }()

    static var isChinese: Bool { code == "zh" }

    /// 界面文案表，由 Story.load() 从 texts/<code>.json 的 ui 段里读进来
    private static var ui: [String: String] = [:]

    static func loadUI(_ table: [String: String]) { ui = table }

    /// 取一条界面文案。缺了就返回 key 本身，一眼能看出漏了哪条
    static func t(_ key: String) -> String { ui[key] ?? key }

    static func t(_ key: String, int n: Int) -> String {
        (ui[key] ?? key).replacingOccurrences(of: "%d", with: "\(n)")
    }

    static func t(_ key: String, str: String) -> String {
        (ui[key] ?? key).replacingOccurrences(of: "%s", with: str)
    }

    /// "12 月 9 日" 或 "Dec 9"
    static func monthDay(month: Int, day: Int) -> String {
        if isChinese { return "\(month) 月 \(day) 日" }
        var c = DateComponents()
        c.year = 2000
        c.month = month
        c.day = day
        guard let date = Calendar(identifier: .gregorian).date(from: c) else {
            return "\(month)/\(day)"
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.setLocalizedDateFormatFromTemplate("MMMd")
        return f.string(from: date)
    }

    /// 日记里"它写的那句"和"你写的那句"之间的分隔
    static var entrySeparator: String { isChinese ? "　" : " — " }

    /// 内置皮肤的中文名在英文界面下换个叫法；用户自己建的皮肤原样显示
    static func skinName(_ name: String) -> String {
        guard !isChinese else { return name }
        switch name {
        case "小满": return "Xiaoman"
        case "煤球": return "Coalball"
        default: return name
        }
    }
}
