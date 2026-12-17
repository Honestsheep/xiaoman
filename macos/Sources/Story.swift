import Foundation

/// 文案挑选：对应 Godot 的 story.gd
enum Story {
    static var texts: [String: [[String: String]]] = [:]

    /// 今天真实发生过的事，用来写"有依据"的日记
    struct DayFacts {
        var hours = 0
        var minutes = 0
        var switches = 0
        var away = 0
        var maxIdle = 0
        var uniqueApps = 0
        var topApp = ""
        var topMinutes = 0
        var firstAt = ""
    }

    /// 依次把 %d（含 %02d 补零）换掉，再把 %s 换掉
    static func format(_ t: String, nums: [Int], str: String = "") -> String {
        var out = t
        for n in nums {
            let zero = out.range(of: "%02d")
            let plain = out.range(of: "%d")
            switch (zero, plain) {
            case let (a?, b?) where a.lowerBound < b.lowerBound:
                out.replaceSubrange(a, with: String(format: "%02d", n))
            case let (_, b?):
                out.replaceSubrange(b, with: "\(n)")
            case let (a?, nil):
                out.replaceSubrange(a, with: String(format: "%02d", n))
            default:
                break
            }
        }
        if !str.isEmpty { out = out.replacingOccurrences(of: "%s", with: str) }
        return out
    }

    /// 从"今天真发生了什么"里挑一句；数据不够或今天写过就不给
    static func factLine(_ f: DayFacts, used: Set<String>) -> [String: String]? {
        guard let pool = texts["fact"], !pool.isEmpty else { return nil }
        var candidates: [[String: String]] = []
        for one in pool {
            let k = one["k"] ?? ""
            var nums: [Int] = []
            var str = ""
            switch k {
            case "active":
                guard f.hours > 0 || f.minutes >= 10 else { continue }
                nums = [f.hours, f.minutes]
            case "top":
                guard !f.topApp.isEmpty, f.topMinutes >= 5 else { continue }
                str = f.topApp
                nums = [f.topMinutes]
            case "switches":
                guard f.switches >= 15 else { continue }
                nums = [f.switches]
            case "away":
                guard f.away >= 1 else { continue }
                nums = [f.away]
            case "first":
                let parts = f.firstAt.split(separator: ":")
                guard parts.count == 2, let h = Int(parts[0]) else { continue }
                nums = [h, Int(parts[1]) ?? 0]
            case "idle":
                guard f.maxIdle >= 10 else { continue }
                nums = [f.maxIdle]
            case "apps":
                guard f.uniqueApps >= 3 else { continue }
                nums = [f.uniqueApps]
            default:
                continue
            }
            var copy = one
            let filled = format(one["t"] ?? "", nums: nums, str: str)
            if used.contains(filled) { continue }
            copy["t"] = filled
            candidates.append(copy)
        }
        return candidates.randomElement()
    }

    /// 读文案：先按系统语言找 texts/<lang>.json，读不到就退到另一种，再退到内置默认
    static func load() {
        let order = Lang.code == "zh" ? ["zh", "en"] : ["en", "zh"]
        for name in order {
            let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "texts")
                ?? Bundle.main.url(forResource: name, withExtension: "json")
            guard let url = url,
                  let data = try? Data(contentsOf: url),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            var uiTable: [String: String] = [:]
            for (k, v) in obj {
                if k == "ui" {
                    for (uk, uv) in (v as? [String: Any]) ?? [:] {
                        if let s = uv as? String { uiTable[uk] = s }
                    }
                    continue
                }
                guard let arr = v as? [[String: Any]] else { continue }
                texts[k] = arr.map { d in
                    var m: [String: String] = [:]
                    if let t = d["t"] as? String { m["t"] = t }
                    if let e = d["e"] as? String { m["e"] = e }
                    if let mo = d["m"] as? String { m["m"] = mo }
                    if let kk = d["k"] as? String { m["k"] = kk }
                    return m
                }
            }
            Lang.loadUI(uiTable)
            return
        }
    }

    static func pick(_ key: String) -> [String: String] {
        guard let pool = texts[key], let one = pool.randomElement() else { return [:] }
        return one
    }

    /// 季节句按月份筛：带 m 字段的只在对应月份出现，没带的全年可用
    static func pickSeason(month: Int) -> [String: String] {
        guard let pool = texts["season"], !pool.isEmpty else { return [:] }
        let usable = pool.filter { one in
            guard let m = one["m"], !m.isEmpty else { return true }
            return m.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }.contains(month)
        }
        return usable.randomElement() ?? [:]
    }

    static func slot(_ hour: Int) -> String {
        switch hour {
        case 5..<9: return "dawn"
        case 9..<17: return "day"
        case 17..<20: return "dusk"
        case 20..<24: return "night"
        default: return "late"
        }
    }

    /// 今天该写哪几条
    static func entriesForNow(hour: Int, days: Int) -> [[String: String]] {
        var out: [[String: String]] = []
        let first = pick(slot(hour))
        if !first.isEmpty { out.append(first) }

        if days == 7, let w = optional("week1") {
            var list = [w]
            if let n = optional("week1_note") { list.append(n) }
            return list
        }
        if days == 30, let m = optional("month1") {
            var list = [m]
            if let n = optional("month1_note") { list.append(n) }
            return list
        }
        if days > 1, days == 100 || days == 365 || days % 100 == 0, let a = optional("anniversary") {
            var d = a
            d["t"] = String(format: d["t"] ?? "", days)
            return [d]
        }

        let roll = Double.random(in: 0...1)
        let isWeekend = Calendar.current.isDateInWeekend(Date())
        var second: [String: String] = [:]
        if isWeekend && roll < 0.45 {
            second = pick("weekend")
        } else if roll < 0.70 {
            let month = Calendar.current.component(.month, from: Date())
            second = pickSeason(month: month)
        } else {
            second = pick("finding")
        }
        if !second.isEmpty { out.append(second) }
        return out
    }

    private static func optional(_ key: String) -> [String: String]? {
        let one = pick(key)
        return one.isEmpty ? nil : one
    }

    static func absenceLine(gapHours: Int) -> [String: String] {
        if gapHours >= 168 { return pick("away_very_long") }
        if gapHours >= 48 { return pick("away_long") }
        return pick("away_short")
    }

    /// 把文案里的 %d 换成真实数字（目前只有 anniversary 和 unread 用到）
    static func fill(_ t: String, _ n: Int) -> String {
        t.replacingOccurrences(of: "%d", with: "\(n)")
    }

    static func greet(hour: Int, unread: Int) -> [String: String] {
        if unread > 0 {
            let cat = slot(hour)
            let line = pick(cat)
            if !line.isEmpty { return line }
        }
        let idle = pick("idle")
        return idle
    }
}


extension Dictionary where Key == String, Value == String {
    var nonEmpty: [String: String]? { isEmpty ? nil : self }
}
