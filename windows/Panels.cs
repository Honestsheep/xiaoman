using System;
using System.Collections.Generic;
using System.Linq;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace XiaoMan;

static class PanelStyle
{
    public static readonly FontFamily Font = new("Microsoft YaHei UI, Segoe UI");
    public static readonly Brush Ink = new SolidColorBrush(Color.FromRgb(0x3a, 0x33, 0x2c));
    public static readonly Brush Sub = new SolidColorBrush(Color.FromRgb(0x7a, 0x71, 0x66));

    public static Window Shell(double w, double h)
    {
        return new Window
        {
            WindowStyle = WindowStyle.None,
            AllowsTransparency = true,
            Background = Brushes.Transparent,
            Topmost = true,
            ShowInTaskbar = false,
            ShowActivated = false,
            ResizeMode = ResizeMode.NoResize,
            Width = w,
            Height = h,
            UseLayoutRounding = true
        };
    }

    public static Border Card(UIElement inner, double alpha = 1, double pad = 12)
    {
        var b = new Border
        {
            Background = new SolidColorBrush(Color.FromArgb((byte)(245 * alpha), 0xff, 0xfd, 0xf8)),
            BorderBrush = new SolidColorBrush(Color.FromArgb(60, 0xd7, 0xc9, 0xb4)),
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(12),
            Padding = new Thickness(pad, pad - 2, pad, pad - 2),
            Child = inner
        };
        b.Effect = new System.Windows.Media.Effects.DropShadowEffect
        {
            Color = Color.FromArgb(40, 0x8a, 0x74, 0x5c),
            BlurRadius = 14,
            ShadowDepth = 3,
            Opacity = 0.5
        };
        return b;
    }

    public static TextBlock Text(string s, double size, Brush? brush = null, bool bold = false)
    {
        return new TextBlock
        {
            Text = s,
            FontFamily = Font,
            FontSize = size,
            Foreground = brush ?? Ink,
            FontWeight = bold ? FontWeights.SemiBold : FontWeights.Normal,
            TextWrapping = TextWrapping.Wrap,
            LineHeight = size * 1.55
        };
    }

    /// 先量尺寸再定位。SizeToContent 的窗口第一次 Show 前 ActualWidth/Height 都是 0，
    /// 直接拿它算位置会把面板压到团子身上，所以这里手动量一次。
    public static void PlaceAbove(Window win, Point anchor, double gap = 8)
    {
        var size = Measure(win);
        var wa = SystemParameters.WorkArea;
        var left = Compat.Clamp(anchor.X - size.Width / 2, wa.Left + 8, Math.Max(wa.Left + 8, wa.Right - size.Width - 8));
        var top = anchor.Y - size.Height - gap;
        if (top < wa.Top + 8) top = anchor.Y + gap + 40;    // 上面放不下就放下面
        win.Left = left;
        win.Top = top;
    }

    public static Size Measure(Window win)
    {
        if (win.Content is FrameworkElement fe)
        {
            fe.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
            if (fe.DesiredSize.Width > 0 && fe.DesiredSize.Height > 0) return fe.DesiredSize;
        }
        if (win.ActualWidth > 0 && win.ActualHeight > 0) return new Size(win.ActualWidth, win.ActualHeight);
        return new Size(200, 100);
    }
}

// ───────────────────────── 气泡 ─────────────────────────

sealed class BubbleWindow : Window
{
    readonly TextBlock _text = PanelStyle.Text("", 13);
    readonly Border _border;
    DispatcherTimer? _timer;
    public event Action? Clicked;

    public double Alpha
    {
        get => _alpha;
        set
        {
            _alpha = value;
            if (IsVisible) Redraw();
        }
    }
    double _alpha = 1;

    public BubbleWindow()
    {
        WindowStyle = WindowStyle.None;
        AllowsTransparency = true;
        Background = Brushes.Transparent;
        Topmost = true;
        ShowInTaskbar = false;
        ShowActivated = false;
        ResizeMode = ResizeMode.NoResize;
        SizeToContent = SizeToContent.WidthAndHeight;
        MaxWidth = 300;
        UseLayoutRounding = true;

        _border = PanelStyle.Card(_text);
        _border.MaxWidth = 280;
        _border.MinWidth = 70;
        _text.MaxWidth = 250;
        Content = _border;

        MouseLeftButtonUp += (_, _) => Clicked?.Invoke();
    }

    public void Show(string text, Point anchor, double seconds)
    {
        _text.Text = text;
        Redraw();
        Show();                       // 先显示，让布局算出真实尺寸，再摆位置
        UpdateLayout();
        Place(anchor);
        _timer?.Stop();
        _timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(seconds) };
        _timer.Tick += (_, _) => { _timer?.Stop(); Hide(); };
        _timer.Start();
    }

    void Place(Point anchor)
    {
        var wa = SystemParameters.WorkArea;
        var w = ActualWidth > 0 ? ActualWidth : 160;
        var h = ActualHeight > 0 ? ActualHeight : 40;
        Left = Compat.Clamp(anchor.X - w / 2, wa.Left + 8, Math.Max(wa.Left + 8, wa.Right - w - 8));
        // 气泡整体在头顶上方，底边离头 6px
        Top = anchor.Y - h - 6;
        if (Top < wa.Top + 8) Top = wa.Top + 8;
    }

    public void Redraw()
    {
        var a = Compat.Clamp(_alpha, 0.25, 1);
        _border.Background = new SolidColorBrush(Color.FromArgb((byte)(248 * a), 0xff, 0xfd, 0xf8));
        _border.BorderBrush = new SolidColorBrush(Color.FromArgb((byte)(60 * a), 0xd7, 0xc9, 0xb4));
    }

    public void Follow(Point anchor)
    {
        if (!IsVisible) return;
        Place(anchor);
    }
}

// ───────────────────────── 日记卡片 ─────────────────────────

sealed class CardWindow : Window
{
    readonly TextBlock _head = PanelStyle.Text("", 11, PanelStyle.Sub);
    readonly TextBlock _body = PanelStyle.Text("", 14);
    readonly TextBlock _hint = PanelStyle.Text("", 11, PanelStyle.Sub);

    readonly List<(string head, string body)> _items = new();
    int _index;
    PetController _ctl = null!;
    bool _shown;

    public CardWindow()
    {
        WindowStyle = WindowStyle.None;
        AllowsTransparency = true;
        Background = Brushes.Transparent;
        Topmost = true;
        ShowInTaskbar = false;
        ShowActivated = false;
        ResizeMode = ResizeMode.NoResize;
        SizeToContent = SizeToContent.WidthAndHeight;
        UseLayoutRounding = true;

        var panel = new StackPanel();
        panel.Children.Add(_head);
        panel.Children.Add(_body);
        panel.Children.Add(_hint);
        _body.Margin = new Thickness(0, 6, 0, 8);
        _body.MaxWidth = 250;
        Content = PanelStyle.Card(panel);

        MouseLeftButtonUp += (_, _) => Advance();
        Deactivated += (_, _) => { };
    }

    void Rebuild()
    {
        _items.Clear();
        var d = Diary.Shared;
        foreach (var e in d.Entries())
        {
            var t = e.GetValueOrDefault("t")?.ToString() ?? "";
            var body = e.GetValueOrDefault("text")?.ToString() ?? "";
            _items.Add((Header(), $"{t}{Lang.EntrySeparator}{body}"));
        }
        foreach (var day in Enumerable.Reverse(d.History))
        {
            var date = day.GetValueOrDefault("date")?.ToString() ?? "";
            var dayN = day.GetValueOrDefault("day");
            var head = HistoryHeader(date, Convert.ToInt32(dayN ?? 0));
            if (day.TryGetValue("entries", out var ev) && ev is System.Text.Json.JsonElement je && je.ValueKind == System.Text.Json.JsonValueKind.Array)
            {
                foreach (var e in je.EnumerateArray())
                {
                    var t = e.TryGetProperty("t", out var tt) ? tt.GetString() ?? "" : "";
                    var body = e.TryGetProperty("text", out var tb) ? tb.GetString() ?? "" : "";
                    _items.Add((head, $"{t}{Lang.EntrySeparator}{body}"));
                }
            }
        }
    }

    static string Header() =>
        ComposeHeader(DateTime.Now.Month, DateTime.Now.Day, (int)Diary.Shared.Days);

    static string HistoryHeader(string date, int day)
    {
        var parts = date.Split('-');
        if (parts.Length != 3 || !int.TryParse(parts[1], out var m) || !int.TryParse(parts[2], out var d))
            return date;
        return ComposeHeader(m, d, day);
    }

    /// "小满 · 12 月 15 日 · 第 3 天" / "Xiaoman · Dec 15 · Day 3"
    static string ComposeHeader(int month, int day, int dayNo)
    {
        var parts = new List<string>();
        if (!string.IsNullOrEmpty(Diary.Shared.Name)) parts.Add(Diary.Shared.Name);
        parts.Add(Lang.MonthDay(month, day));
        if (dayNo > 0) parts.Add(Lang.T("card.day", dayNo));
        return string.Join(" · ", parts);
    }

    public void Show(Point anchor, PetController ctl)
    {
        _ctl = ctl;
        Diary.Shared.EnsureToday();
        Rebuild();
        _index = (int)Math.Max(0, Diary.Shared.Read);
        if (_items.Count == 0)
        {
            _head.Text = Header();
            _body.Text = Lang.T("card.empty");
            _hint.Text = Lang.T("card.hintCollapse");
        }
        else
        {
            _index = Compat.Clamp(_index, 0, _items.Count - 1);
            Paint();
        }
        Show();
        UpdateLayout();
        Place(anchor);
    }

    void Paint()
    {
        if (_index < 0 || _index >= _items.Count) return;
        var it = _items[_index];
        _head.Text = it.head;
        _body.Text = it.body;
        _hint.Text = Lang.T("card.hintNext", _index + 1).Replace("%d", _items.Count.ToString());
    }

    void Advance()
    {
        _index++;
        if (_index >= _items.Count)
        {
            Diary.Shared.Read = Diary.Shared.Entries().Count;
            _ctl.CloseCard();
            return;
        }
        if (_index < Diary.Shared.Entries().Count)
            Diary.Shared.Read = Math.Max(Diary.Shared.Read, _index + 1);
        Paint();
    }

    void Place(Point anchor)
    {
        var wa = SystemParameters.WorkArea;
        var w = ActualWidth > 0 ? ActualWidth : 200;
        var h = ActualHeight > 0 ? ActualHeight : 100;
        Left = Compat.Clamp(anchor.X - w / 2, wa.Left + 8, Math.Max(wa.Left + 8, wa.Right - w - 8));
        Top = anchor.Y - h - 6;
        if (Top < wa.Top + 8) Top = wa.Top + 8;
    }
}

sealed class ReplyWindow : Window
{
    readonly TextBox _box = new();
    Action<string>? _submit;

    public ReplyWindow()
    {
        Width = 280;
        SizeToContent = SizeToContent.Height;
        var panel = new StackPanel();
        panel.Children.Add(PanelStyle.Text(Lang.T("reply.title"), 13, PanelStyle.Ink, true));
        _box.FontFamily = PanelStyle.Font;
        _box.FontSize = 13;
        _box.AcceptsReturn = true;
        _box.TextWrapping = TextWrapping.Wrap;
        _box.MinHeight = 70;
        _box.MaxHeight = 140;
        _box.VerticalScrollBarVisibility = ScrollBarVisibility.Auto;
        _box.Margin = new Thickness(0, 8, 0, 8);
        panel.Children.Add(_box);

        var send = new Button { Content = Lang.T("reply.sendWin"), FontFamily = PanelStyle.Font, FontSize = 12, Padding = new Thickness(12, 4, 12, 4) };
        send.Click += (_, _) => Send();
        panel.Children.Add(send);

        Content = PanelStyle.Card(panel);
        _box.KeyDown += (_, e) => { if (e.Key == Key.Enter && Keyboard.Modifiers == ModifierKeys.Control) Send(); };
    }

    void Send()
    {
        var t = _box.Text.Trim();
        if (t.Length == 0) return;
        _submit?.Invoke(t);
        _box.Text = "";
        Hide();
    }

    public void Show(Point anchor, Action<string> onSubmit)
    {
        _submit = onSubmit;
        Show();
        UpdateLayout();
        PanelStyle.PlaceAbove(this, anchor);
        _box.Focus();
    }
}

// ───────────────────────── 起名字 ─────────────────────────

sealed class NameWindow : Window
{
    public string? Result;

    public NameWindow(string current)
    {
        Width = 260;
        SizeToContent = SizeToContent.Height;
        WindowStyle = WindowStyle.None;
        AllowsTransparency = true;
        Background = Brushes.Transparent;
        Topmost = true;
        ShowInTaskbar = false;
        ResizeMode = ResizeMode.NoResize;
        UseLayoutRounding = true;

        var panel = new StackPanel();
        panel.Children.Add(PanelStyle.Text(Lang.T("name.askLine"), 12, PanelStyle.Sub));
        var box = new TextBox { FontFamily = PanelStyle.Font, FontSize = 14, Text = current, Margin = new Thickness(0, 8, 0, 8) };
        panel.Children.Add(box);
        var ok = new Button { Content = Lang.T("name.ok"), FontFamily = PanelStyle.Font, FontSize = 12, Padding = new Thickness(12, 4, 12, 4) };
        ok.Click += (_, _) => { Result = box.Text.Trim(); if (Result.Length > 0) { DialogResult = true; Close(); } };
        panel.Children.Add(ok);
        Content = PanelStyle.Card(panel);
        box.KeyDown += (_, e) => { if (e.Key == Key.Enter) ok.RaiseEvent(new RoutedEventArgs(Button.ClickEvent)); };

        var wa = SystemParameters.WorkArea;
        Left = wa.Left + wa.Width / 2 - Width / 2;
        Top = wa.Top + wa.Height / 2 - 100;
        Loaded += (_, _) => { box.Focus(); box.SelectAll(); };
    }
}

// ───────────────────────── 设置 ─────────────────────────

sealed class SettingsWindow : Window
{
    readonly CheckBox _wander = new() { Content = Lang.T("settings.wander"), FontFamily = PanelStyle.Font, FontSize = 13 };
    readonly CheckBox _onTop = new() { Content = Lang.T("settings.top"), FontFamily = PanelStyle.Font, FontSize = 13 };
    readonly ComboBox _skin = new() { FontFamily = PanelStyle.Font, FontSize = 12, Width = 130 };
    readonly List<string> _skinDirs = new();   // 与下拉项一一对应的文件夹名，显示名可以跟语言走，落盘必须是文件夹名
    readonly StackPanel _scale = new() { Orientation = Orientation.Horizontal };
    Action? _onClose;
    PetController _ctl = null!;

    public SettingsWindow()
    {
        Width = Lang.IsChinese ? 320 : 372;   // 英文标签更长，窗口宽一点才放得下
        SizeToContent = SizeToContent.Height;
        WindowStyle = WindowStyle.None;
        AllowsTransparency = true;
        Background = Brushes.Transparent;
        Topmost = true;
        ShowInTaskbar = false;
        ResizeMode = ResizeMode.NoResize;
        UseLayoutRounding = true;

        var panel = new StackPanel();
        panel.Children.Add(PanelStyle.Text(Lang.T("settings.title"), 15, PanelStyle.Ink, true));
        panel.Children.Add(new Border { Height = 10 });

        panel.Children.Add(_wander);
        panel.Children.Add(_onTop);

        // 大小
        var row = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 8, 0, 0) };
        row.Children.Add(PanelStyle.Text(Lang.T("settings.petSize") + (Lang.IsChinese ? "　" : "  "), 13));
        foreach (var (label, v) in new[] { (Lang.T("settings.small"), 0.85), (Lang.T("settings.medium"), 1.0), (Lang.T("settings.large"), 1.25) })
        {
            var b = new Button
            {
                Content = label, FontFamily = PanelStyle.Font, FontSize = 12,
                Padding = new Thickness(10, 3, 10, 3), Margin = new Thickness(4, 0, 0, 0)
            };
            b.Click += (_, _) =>
            {
                Diary.Shared.UiScaleStored = v;      // 记下来，下次启动还是这个大小
                _ctl.ApplyScale(v);
            };
            row.Children.Add(b);
        }
        panel.Children.Add(row);

        // 皮肤
        var srow = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 10, 0, 0) };
        srow.Children.Add(PanelStyle.Text(Lang.T("settings.skin") + (Lang.IsChinese ? "　" : "  "), 13));
        _skin.Width = 140;
        srow.Children.Add(_skin);
        var open = new Button
        {
            Content = Lang.T("settings.skinOpen"), FontFamily = PanelStyle.Font, FontSize = 11,
            Padding = new Thickness(8, 2, 8, 2), Margin = new Thickness(6, 0, 0, 0)
        };
        open.Click += (_, _) =>
        {
            try
            {
                Directory.CreateDirectory(Paths.SkinRoot);
                System.Diagnostics.Process.Start("explorer.exe", $"\"{Paths.SkinRoot}\"");
            }
            catch { }
        };
        srow.Children.Add(open);
        panel.Children.Add(srow);
        var skinHint = PanelStyle.Text(Lang.T("settings.skinHint"), 11, PanelStyle.Sub);
        skinHint.Margin = new Thickness(0, 4, 0, 0);
        skinHint.MaxWidth = 270;
        panel.Children.Add(skinHint);
        _skin.SelectionChanged += (_, _) =>
        {
            if (_ready && _skin.SelectedIndex >= 0 && _skin.SelectedIndex < _skinDirs.Count)
            {
                Skin.SetCurrent(_skinDirs[_skin.SelectedIndex]);
                _ctl.RefreshSkin();
            }
        };

        // 今天先别说话
        var quiet = new Button
        {
            Content = Lang.T("settings.quiet"), FontFamily = PanelStyle.Font, FontSize = 12,
            Padding = new Thickness(10, 4, 10, 4), Margin = new Thickness(0, 12, 0, 0), HorizontalAlignment = HorizontalAlignment.Left
        };
        quiet.Click += (_, _) =>
        {
            var d = Diary.Shared;
            var until = d.QuietUntil;
            if (until > Diary.Now())
            {
                d.QuietUntil = 0;
                quiet.Content = Lang.T("settings.quiet");
            }
            else
            {
                var end = DateTime.Today.AddDays(1);
                d.QuietUntil = new DateTimeOffset(end).ToUnixTimeSeconds();
                quiet.Content = Lang.T("settings.quietOn");
            }
        };
        panel.Children.Add(quiet);

        var close = new Button
        {
            Content = Lang.T("settings.collapse"), FontFamily = PanelStyle.Font, FontSize = 12,
            Padding = new Thickness(12, 4, 12, 4), Margin = new Thickness(0, 12, 0, 0), HorizontalAlignment = HorizontalAlignment.Left
        };
        close.Click += (_, _) => Hide();
        panel.Children.Add(close);

        Content = PanelStyle.Card(panel, 1, 16);

        // 只绑一次：以前每次打开设置都重新 += 一遍，点一下会触发 N 次
        _wander.Checked += (_, _) => { Diary.Shared.Wander = true; _ctl.ApplyWander(); };
        _wander.Unchecked += (_, _) => { Diary.Shared.Wander = false; _ctl.ApplyWander(); };
        _onTop.Checked += (_, _) => { Diary.Shared.OnTop = true; _ctl.SetOnTop(true); };
        _onTop.Unchecked += (_, _) => { Diary.Shared.OnTop = false; _ctl.SetOnTop(false); };
    }

    bool _ready;

    public void Show(Point anchor, PetController ctl, Action onClose)
    {
        _ctl = ctl;
        _onClose = onClose;
        _ready = false;

        _wander.IsChecked = Diary.Shared.Wander;
        _onTop.IsChecked = Diary.Shared.OnTop;

        _skin.Items.Clear();
        _skinDirs.Clear();
        foreach (var s in Skin.AllOrFallback())
        {
            _skinDirs.Add(Skin.FolderOf(s));
            _skin.Items.Add(Lang.SkinName(Skin.DisplayName(s)));
        }
        var curFolder = Skin.CurrentName();
        if (curFolder.Length == 0) curFolder = Skin.FolderOf(Skin.Current());
        var ci = _skinDirs.IndexOf(curFolder);
        if (ci >= 0) _skin.SelectedIndex = ci;
        _ready = true;

        Show();
        UpdateLayout();
        PanelStyle.PlaceAbove(this, anchor);
    }
}
