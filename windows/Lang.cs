using System;
using System.Collections.Generic;
using System.Globalization;

namespace XiaoMan;

/// <summary>
/// 界面语言：跟着系统显示语言走，中文环境用中文，其余一律英文。
/// 调试时可以设环境变量强制指定：set XM_LANG=en
/// </summary>
static class Lang
{
    public static readonly string Code = Detect();

    static string Detect()
    {
        var forced = Environment.GetEnvironmentVariable("XM_LANG");
        if (!string.IsNullOrEmpty(forced))
            return forced!.Trim().ToLowerInvariant().StartsWith("zh") ? "zh" : "en";
        return CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "zh" ? "zh" : "en";
    }

    public static bool IsChinese => Code == "zh";

    static readonly Dictionary<string, string> _ui = new();

    public static void LoadUI(Dictionary<string, string> table)
    {
        _ui.Clear();
        foreach (var kv in table) _ui[kv.Key] = kv.Value;
    }

    /// 取一条界面文案。缺了就返回 key 本身，一眼能看出漏了哪条
    public static string T(string key) => _ui.TryGetValue(key, out var v) ? v : key;

    public static string T(string key, int n) =>
        T(key).Replace("%d", n.ToString(CultureInfo.InvariantCulture));

    public static string T(string key, string s) => T(key).Replace("%s", s);

    /// "12 月 9 日" 或 "Dec 9"
    public static string MonthDay(int month, int day) =>
        IsChinese
            ? $"{month} 月 {day} 日"
            : new DateTime(2000, month, day).ToString("MMM d", CultureInfo.GetCultureInfo("en-US"));

    /// 内置皮肤的中文名在英文界面下换个叫法；用户自己建的皮肤原样显示
    public static string SkinName(string name) =>
        IsChinese ? name : name switch
        {
            "小满" => "Xiaoman",
            "煤球" => "Coalball",
            _ => name,
        };

    /// 日记里"它写的那句"和"你写的那句"之间的分隔
    public static string EntrySeparator => IsChinese ? "　" : " — ";
}
