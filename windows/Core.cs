using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Windows;
using System.Windows.Media;

namespace XiaoMan;

// ───────────────────────────── 路径 ─────────────────────────────

static class Paths
{
    public static string DataDir =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "小满的日记");

    public static string SavePath => Path.Combine(DataDir, "save.json");
    public static string HistoryPath => Path.Combine(DataDir, "history.json");

    /// 皮肤放在「文稿」里，和 macOS 版同一套目录结构
    public static string UserRoot =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "小满");

    public static string SkinRoot => Path.Combine(UserRoot, "皮肤");

    /// 随程序自带的皮肤，第一次启动时铺到「文档\小满\皮肤」里，保证开箱就有的换
    public static string BuiltinSkinRoot =>
        Path.Combine(AppContext.BaseDirectory, "Resources", "skins");

    /// 文案按语言分文件：texts/zh.json、texts/en.json
    public static string TextsDir =>
        Path.Combine(AppContext.BaseDirectory, "Resources", "texts");

    public static string TextPath(string code) => Path.Combine(TextsDir, code + ".json");
}

// ───────────────────────────── 颜色 ─────────────────────────────

static class Theme
{
    public static Color Body = Hex("#f9e9d4");
    public static Color BodyShade = Hex("#f0d7ba");
    public static Color BodyEdge = Hex("#ddbb99");
    public static Color Leaf = Hex("#81bc77");
    public static Color LeafDark = Hex("#5f9c58");
    public static Color Ink = Hex("#342d27");
    public static Color Cheek = Hex("#f1c4ad");

    public static Color Hex(string s)
    {
        s = s.TrimStart('#');
        if (s.Length == 6 && uint.TryParse(s, NumberStyles.HexNumber, null, out var v))
            return Color.FromRgb((byte)(v >> 16), (byte)(v >> 8), (byte)v);
        return Colors.Transparent;
    }
}

// ───────────────────────────── 皮肤 ─────────────────────────────

sealed class Skin
{
    public string Name = "小满";
    public string Dir = "";
    public Color Body = Theme.Body;
    public Color BodyShade = Theme.BodyShade;
    public Color BodyEdge = Theme.BodyEdge;
    public Color Leaf = Theme.Leaf;
    public Color LeafDark = Theme.LeafDark;
    public Color Ink = Theme.Ink;
    public Color Cheek = Theme.Cheek;
    public double CheekAlpha = 0.5;
    public string Ears = "none";
    public string Tail = "none";
    public string Hair = "none";
    public Color EarIn = Color.FromRgb(0xf2, 0xb0, 0xbc);
    public Color HairColor = Color.FromRgb(0x73, 0xc7, 0xc2);
    public double ImageSize = 220;
    public Point ImageShift = new(0, 20);

    /// 贴图皮肤：给了表情图就直接贴图，矢量部件不再画
    public readonly Dictionary<string, ImageSource> Images = new();

    public ImageSource? ImageOf(string expr) =>
        Images.TryGetValue(expr, out var v) ? v : Images.TryGetValue("calm", out var c) ? c : null;

    public static readonly Skin Default = new();

    public static Skin? Load(string dir)
    {
        var file = Path.Combine(dir, "skin.json");
        if (!File.Exists(file)) return null;
        try
        {
            using var doc = JsonDocument.Parse(File.ReadAllText(file));
            var d = doc.RootElement;
            var s = new Skin { Dir = dir, Name = Str(d, "name", Path.GetFileName(dir)) };
            s.Body = ColorOf(d, "body", s.Body);
            s.BodyShade = ColorOf(d, "body_shade", s.BodyShade);
            s.BodyEdge = ColorOf(d, "body_edge", s.BodyEdge);
            s.Leaf = ColorOf(d, "leaf", s.Leaf);
            s.LeafDark = ColorOf(d, "leaf_dark", s.LeafDark);
            s.Ink = ColorOf(d, "ink", s.Ink);
            s.Cheek = ColorOf(d, "cheek", s.Cheek);
            s.CheekAlpha = Dbl(d, "cheek_alpha", s.CheekAlpha);
            s.Ears = Str(d, "ears", "none");
            s.Tail = Str(d, "tail", "none");
            s.Hair = Str(d, "hair", "none");
            s.EarIn = ColorOf(d, "ear_color", s.EarIn);
            s.HairColor = ColorOf(d, "hair_color", s.HairColor);
            s.ImageSize = Dbl(d, "image_size", s.ImageSize);
            if (d.TryGetProperty("image_shift", out var sh) && sh.ValueKind == JsonValueKind.Array)
            {
                var parts = sh.EnumerateArray().ToArray();
                if (parts.Length >= 2) s.ImageShift = new Point(parts[0].GetDouble(), parts[1].GetDouble());
            }
            if (d.TryGetProperty("images", out var im) && im.ValueKind == JsonValueKind.Object)
                foreach (var kv in im.EnumerateObject())
                {
                    if (kv.Value.ValueKind != JsonValueKind.String) continue;
                    var p = Path.Combine(dir, kv.Value.GetString() ?? "");
                    if (!File.Exists(p)) continue;
                    try
                    {
                        var bmp = new System.Windows.Media.Imaging.BitmapImage();
                        bmp.BeginInit();
                        bmp.UriSource = new Uri(p);
                        bmp.CacheOption = System.Windows.Media.Imaging.BitmapCacheOption.OnLoad;
                        bmp.EndInit();
                        bmp.Freeze();
                        s.Images[kv.Name] = bmp;
                    }
                    catch { }
                }
            return s;
        }
        catch { return null; }
    }

    static string Str(JsonElement d, string k, string def) =>
        d.TryGetProperty(k, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() ?? def : def;

    static double Dbl(JsonElement d, string k, double def) =>
        d.TryGetProperty(k, out var v) && v.ValueKind == JsonValueKind.Number ? v.GetDouble() : def;

    static Color ColorOf(JsonElement d, string k, Color def)
    {
        var s = Str(d, k, "");
        return s.Length == 0 ? def : Theme.Hex(s);
    }

    static Skin? _current;
    public static void ResetCache() => _current = null;

    /// 第一次启动时把随程序自带的皮肤铺到「文档\小满\皮肤」，用户就能在设置里直接换
    public static void SeedBuiltins()
    {
        try
        {
            Directory.CreateDirectory(Paths.SkinRoot);
            if (Directory.Exists(Paths.BuiltinSkinRoot))
                foreach (var src in Directory.GetDirectories(Paths.BuiltinSkinRoot))
                {
                    var name = Path.GetFileName(src);
                    var dst = Path.Combine(Paths.SkinRoot, name);
                    if (Directory.Exists(dst)) continue;
                    Directory.CreateDirectory(dst);
                    foreach (var f in Directory.GetFiles(src))
                        File.Copy(f, Path.Combine(dst, Path.GetFileName(f)));
                }
            // 自己做形象的说明也一起铺过去，跟着界面语言走
            var docName = Lang.IsChinese ? "使用说明-自己做形象.txt" : "Making-Your-Own-Skin.txt";
            var doc = Path.Combine(AppContext.BaseDirectory, "Resources", docName);
            var docDst = Path.Combine(Paths.UserRoot, docName);
            if (File.Exists(doc) && !File.Exists(docDst))
            {
                Directory.CreateDirectory(Paths.UserRoot);
                File.Copy(doc, docDst);
            }
        }
        catch { }
    }

    public static string CurrentName()
    {
        try
        {
            var flag = Path.Combine(Paths.SkinRoot, "当前.txt");
            return File.Exists(flag) ? File.ReadAllText(flag).Trim() : "";
        }
        catch { return ""; }
    }

    public static void SetCurrent(string name)
    {
        try
        {
            Directory.CreateDirectory(Paths.SkinRoot);
            File.WriteAllText(Path.Combine(Paths.SkinRoot, "当前.txt"), name);
        }
        catch { }
        _current = null;
    }

    public static Skin Current()
    {
        if (_current != null) return _current;
        var name = CurrentName();
        if (name.Length > 0)
        {
            var s = Load(Path.Combine(Paths.SkinRoot, name));
            if (s != null) { _current = s; return s; }
        }
        _current = Default;
        return _current;
    }

    /// 所有皮肤；一个都没有时至少给个默认，别让下拉框是空的
    public static List<Skin> AllOrFallback()
    {
        var list = All();
        if (list.Count == 0) list.Add(Default);
        return list;
    }

    public static string DisplayName(Skin s) =>
        string.IsNullOrEmpty(s.Dir) ? Lang.T("skin.default") : Path.GetFileName(s.Dir);

    /// 皮肤文件夹名（写进 当前.txt 的就是它，不能被本地化）
    public static string FolderOf(Skin s) =>
        string.IsNullOrEmpty(s.Dir) ? "" : Path.GetFileName(s.Dir);

    public static List<Skin> All()
    {
        var list = new List<Skin>();
        try
        {
            if (Directory.Exists(Paths.SkinRoot))
                foreach (var d in Directory.GetDirectories(Paths.SkinRoot).OrderBy(x => x))
                {
                    var s = Load(d);
                    if (s != null) list.Add(s);
                }
        }
        catch { }
        return list;
    }
}

// ───────────────────────────── 存档 ─────────────────────────────

sealed class Diary
{
    public static readonly Diary Shared = new();

    Dictionary<string, object?> _data = new();
    List<Dictionary<string, object?>> _history = new();

    Diary()
    {
        try { Directory.CreateDirectory(Paths.DataDir); } catch { }
        Load();
    }

    void Load()
    {
        try
        {
            if (File.Exists(Paths.SavePath))
                _data = JsonSerializer.Deserialize<Dictionary<string, object?>>(File.ReadAllText(Paths.SavePath)) ?? new();
        }
        catch { _data = new(); }
        try
        {
            if (File.Exists(Paths.HistoryPath))
                _history = JsonSerializer.Deserialize<List<Dictionary<string, object?>>>(File.ReadAllText(Paths.HistoryPath)) ?? new();
        }
        catch { _history = new(); }
    }

    public void Save()
    {
        try
        {
            Directory.CreateDirectory(Paths.DataDir);
            var opt = new JsonSerializerOptions { WriteIndented = true };
            var tmp = Paths.SavePath + ".tmp";
            File.WriteAllText(tmp, JsonSerializer.Serialize(_data, opt));
            MoveOverwrite(tmp, Paths.SavePath);
        }
        catch { }
    }

    void SaveHistory()
    {
        try
        {
            var opt = new JsonSerializerOptions { WriteIndented = true };
            var tmp = Paths.HistoryPath + ".tmp";
            File.WriteAllText(tmp, JsonSerializer.Serialize(_history, opt));
            MoveOverwrite(tmp, Paths.HistoryPath);
        }
        catch { }
    }

    static void MoveOverwrite(string src, string dst)
    {
        if (File.Exists(dst)) File.Delete(dst);
        File.Move(src, dst);
    }

    // ── 基础读写 ──
    // 存进字典的可能是 JsonElement（从磁盘读的），也可能是 CLR 值（刚写进去还没存盘的），
    // 两种都要认，否则“刚设置完立刻读”会读到默认值 —— 之前“不让动”不生效就是这个坑。
    static JsonElement? El(object? v)
    {
        if (v is JsonElement e) return e;
        if (v is null) return null;
        return JsonSerializer.SerializeToElement(v);
    }

    string? S(string k) => _data.TryGetValue(k, out var v) ? El(v) switch
    {
        null => null,
        { ValueKind: JsonValueKind.String } e => e.GetString(),
        { ValueKind: JsonValueKind.Null } => null,
        { } e => e.ToString()
    } : null;
    void SetS(string k, string v) { _data[k] = JsonSerializer.SerializeToElement(v); Save(); }
    double N(string k) => _data.TryGetValue(k, out var v) && El(v) is { ValueKind: JsonValueKind.Number } e && e.TryGetDouble(out var d) ? d : 0;
    void SetN(string k, double v) { _data[k] = JsonSerializer.SerializeToElement(v); Save(); }
    bool B(string k, bool def) => _data.TryGetValue(k, out var v) && El(v) is { ValueKind: JsonValueKind.True or JsonValueKind.False } e ? e.GetBoolean() : def;
    void SetB(string k, bool v) { _data[k] = JsonSerializer.SerializeToElement(v); Save(); }

    public string Name { get => S("name") ?? ""; set => SetS("name", value); }
    public double Days => N("days") <= 0 ? 1 : N("days");
    public double Read { get => N("read"); set => SetN("read", value); }
    public double FontScale => N("font_scale") <= 0 ? 1 : N("font_scale");
    public double UiScaleStored { get => N("ui_scale"); set => SetN("ui_scale", value); }
    public double BubbleAlpha { get => Compat.Clamp(N("card_alpha") <= 0 ? 1 : N("card_alpha"), 0.25, 1); set => SetN("card_alpha", value); }
    public bool OnTop { get => B("on_top", true); set => SetB("on_top", value); }
    public bool Wander { get => B("wander", true); set => SetB("wander", value); }
    public double QuietUntil { get => N("quiet_until"); set => SetN("quiet_until", value); }
    public double LastSeen { get => N("last_seen"); set => SetN("last_seen", value); }
    public bool Quiet => QuietUntil > Now();

    public static double Now() => DateTimeOffset.UtcNow.ToUnixTimeSeconds();
    public static string TodayKey() => DateTime.Now.ToString("yyyy-MM-dd");

    public List<Dictionary<string, object?>> Entries()
    {
        if (_data.TryGetValue("today_entries", out var v) && El(v) is { ValueKind: JsonValueKind.Array } e)
            return JsonSerializer.Deserialize<List<Dictionary<string, object?>>>(e.GetRawText()) ?? new();
        return new();
    }

    void SetEntries(List<Dictionary<string, object?>> list) { _data["today_entries"] = JsonSerializer.SerializeToElement(list); Save(); }

    public double Unread => Math.Max(0, Entries().Count - Read);

    public void AddEntry(string text, string expr)
    {
        var list = Entries();
        list.Add(new Dictionary<string, object?>
        {
            ["t"] = DateTime.Now.ToString("HH:mm"),
            ["e"] = expr,
            ["text"] = text
        });
        SetEntries(list);
    }

    public List<Dictionary<string, object?>> History => _history;

    public void EnsureToday()
    {
        var today = TodayKey();
        if (S("today_date") == today)
        {
            if (!_data.ContainsKey("days")) SetN("days", 1);
            return;
        }
        var prev = S("today_date");
        if (prev != null)
        {
            Archive(prev);
            SetN("days", Days + 1);
        }
        else SetN("days", 1);
        _data["today_date"] = today;
        _data["today_entries"] = JsonSerializer.SerializeToElement(new List<Dictionary<string, object?>>());
        _data["today_facts"] = JsonSerializer.SerializeToElement(new Dictionary<string, object?>());
        SetN("read", 0);
        Save();
    }

    void Archive(string date)
    {
        var list = Entries();
        if (list.Count == 0) return;
        if (_history.Any(h => h.TryGetValue("date", out var d) && d?.ToString() == date)) return;
        _history.Add(new Dictionary<string, object?>
        {
            ["date"] = date,
            ["day"] = Days,
            ["entries"] = list
        });
        if (_history.Count > 400) _history.RemoveRange(0, _history.Count - 400);
        SaveHistory();
    }
}

// ───────────────────────────── 文案 ─────────────────────────────

sealed class Story
{
    static Dictionary<string, List<Dictionary<string, string>>> _texts = new();

    /// 读文案：先按系统语言找 texts/<lang>.json，读不到就退到另一种
    public static void Load()
    {
        var order = Lang.Code == "zh" ? new[] { "zh", "en" } : new[] { "en", "zh" };
        foreach (var code in order)
        {
            var path = Paths.TextPath(code);
            if (!File.Exists(path)) continue;
            try
            {
                using var doc = JsonDocument.Parse(File.ReadAllText(path));
                var ui = new Dictionary<string, string>();
                foreach (var kv in doc.RootElement.EnumerateObject())
                {
                    if (kv.Name == "ui")
                    {
                        foreach (var u in kv.Value.EnumerateObject())
                            if (u.Value.ValueKind == JsonValueKind.String)
                                ui[u.Name] = u.Value.GetString() ?? "";
                        continue;
                    }
                    if (kv.Value.ValueKind != JsonValueKind.Array) continue;
                    var list = new List<Dictionary<string, string>>();
                    foreach (var item in kv.Value.EnumerateArray())
                    {
                        var m = new Dictionary<string, string>();
                        foreach (var f in item.EnumerateObject())
                            if (f.Value.ValueKind == JsonValueKind.String) m[f.Name] = f.Value.GetString() ?? "";
                        if (m.ContainsKey("t")) list.Add(m);
                    }
                    _texts[kv.Name] = list;
                }
                Lang.LoadUI(ui);
                return;
            }
            catch { }
        }
    }

    public static Dictionary<string, string> Pick(string key)
    {
        if (_texts.TryGetValue(key, out var pool) && pool.Count > 0)
        {
            var one = pool[Compat.Rng.Next(pool.Count)];
            return new Dictionary<string, string>(one);
        }
        return new();
    }

    public static string Slot(int hour) => hour switch
    {
        >= 5 and < 9 => "dawn",
        >= 9 and < 17 => "day",
        >= 17 and < 20 => "dusk",
        >= 20 => "night",
        _ => "late"
    };

    public static Dictionary<string, string> PickSeason(int month)
    {
        if (!_texts.TryGetValue("season", out var pool) || pool.Count == 0) return new();
        var usable = pool.Where(one =>
        {
            if (!one.TryGetValue("m", out var m) || string.IsNullOrEmpty(m)) return true;
            return m.Split(',').Select(x => int.TryParse(x.Trim(), out var n) ? n : -1).Contains(month);
        }).ToList();
        return usable.Count == 0 ? new() : usable[Compat.Rng.Next(usable.Count)];
    }

    static Dictionary<string, string>? Optional(string key)
    {
        var one = Pick(key);
        return one.Count == 0 ? null : one;
    }

    public static List<Dictionary<string, string>> EntriesForNow(int hour, double days)
    {
        var outList = new List<Dictionary<string, string>>();
        var first = Pick(Slot(hour));
        if (first.Count > 0) outList.Add(first);

        if (days == 7 && Optional("week1") is { } w)
        {
            outList.Clear();
            outList.Add(w);
            if (Optional("week1_note") is { } n) outList.Add(n);
            return outList;
        }
        if (days == 30 && Optional("month1") is { } m)
        {
            outList.Clear();
            outList.Add(m);
            if (Optional("month1_note") is { } n) outList.Add(n);
            return outList;
        }
        if (days > 1 && (days == 100 || days == 365 || days % 100 == 0) && Optional("anniversary") is { } a)
        {
            a["t"] = (a.GetValueOrDefault("t") ?? "").Replace("%d", days.ToString(CultureInfo.InvariantCulture));
            return new List<Dictionary<string, string>> { a };
        }

        var roll = Compat.Rng.NextDouble();
        var weekend = DateTime.Now.DayOfWeek is DayOfWeek.Saturday or DayOfWeek.Sunday;
        var second = weekend && roll < 0.45 ? Pick("weekend")
                   : roll < 0.70 ? PickSeason(DateTime.Now.Month)
                   : Pick("finding");
        if (second.Count > 0) outList.Add(second);
        return outList;
    }

    public static Dictionary<string, string> AbsenceLine(double gapHours) =>
        gapHours >= 168 ? Pick("away_very_long")
        : gapHours >= 48 ? Pick("away_long")
        : Pick("away_short");

    public static string Fill(string t, int n) => t.Replace("%d", n.ToString(CultureInfo.InvariantCulture));

    /// 依次把 %d（含 %02d 补零）换掉，再把 %s 换掉 —— 和 macOS 版同一套规则
    public static string Format(string t, int[] nums, string str = "")
    {
        var outText = t;
        foreach (var n in nums)
        {
            var zero = outText.IndexOf("%02d", StringComparison.Ordinal);
            var plain = outText.IndexOf("%d", StringComparison.Ordinal);
            if (zero >= 0 && (plain < 0 || zero < plain))
                outText = outText.Remove(zero, 4).Insert(zero, n.ToString("00", CultureInfo.InvariantCulture));
            else if (plain >= 0)
                outText = outText.Remove(plain, 2).Insert(plain, n.ToString(CultureInfo.InvariantCulture));
            else break;
        }
        if (!string.IsNullOrEmpty(str)) outText = outText.Replace("%s", str);
        return outText;
    }
}
