using System;
using System;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Threading;

namespace XiaoMan;

public sealed class PetController
{
    readonly PetCanvas _canvas = new();
    Window _win = null!;
    readonly BubbleWindow _bubble = new();
    readonly CardWindow _card = new();
    SettingsWindow? _settingsW;
    ReplyWindow? _replyW;

    // 界面串要等 Story.Load() 之后才装进 Lang，窗口早建会拿到裸 key，所以延迟创建
    SettingsWindow Settings => _settingsW ??= new SettingsWindow();
    ReplyWindow Reply => _replyW ??= new ReplyWindow();
    readonly Diary _diary = Diary.Shared;

    DispatcherTimer? _wanderTimer, _speakTimer, _entryTimer, _idleTimer;
    bool _cardOpen, _settingsOpen;
    double _homeX;
    double _breathT;
    double _blink = 0, _blinkT = 3;
    bool _dragging;

    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);
    [StructLayout(LayoutKind.Sequential)] struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }

    static double IdleSeconds()
    {
        var l = new LASTINPUTINFO { cbSize = (uint)Marshal.SizeOf<LASTINPUTINFO>() };
        if (!GetLastInputInfo(ref l)) return 0;
        return Compat.TickSeconds(l.dwTime);
    }

    public void Boot()
    {
        Story.Load();
        var prevSeen = _diary.LastSeen;
        var gapHours = GapHours(prevSeen);
        _diary.EnsureToday();
        MakeWindow();
        Skin.SeedBuiltins();
        RefreshSkin();
        _bubble.Alpha = _diary.BubbleAlpha;
        ScheduleWander();
        ScheduleSpeak(14);
        ScheduleEntries(25);
        StartIdleWatch();
        GreetOnLaunch(gapHours);
        _diary.LastSeen = Diary.Now();
        if (_diary.Entries().Count == 0) WriteEntry();
        StartAnimation();
    }

    void OnDown(object sender, MouseButtonEventArgs e)
    {
        _dragging = true;
        _moved = false;
        _downLeft = _win.Left;
        _downTop = _win.Top;
        _downScreen = _win.PointToScreen(e.GetPosition(_win));
        _win.CaptureMouse();
    }

    bool _moved;
    double _downLeft, _downTop;
    Point _downScreen;

    void MakeWindow()
    {
        var s = UiScale();
        _canvas.UiScale = s;
        var w = PetCanvas.W * s * PetCanvas.ArtScale;
        var h = PetCanvas.H * s * PetCanvas.ArtScale;

        _win = new Window
        {
            WindowStyle = WindowStyle.None,
            AllowsTransparency = true,
            Background = Brushes.Transparent,
            Topmost = _diary.OnTop,
            ShowInTaskbar = false,
            ShowActivated = false,
            ResizeMode = ResizeMode.NoResize,
            Width = w,
            Height = h,
            Content = _canvas,
            UseLayoutRounding = true,
            SnapsToDevicePixels = true
        };

        _win.SourceInitialized += (_, _) =>
        {
            var src = (HwndSource)HwndSource.FromHwnd(new WindowInteropHelper(_win).Handle);
            src.AddHook(HitTest);
        };

        _win.MouseLeftButtonDown += OnDown;
        _win.MouseLeftButtonUp += (_, _) =>
        {
            _win.ReleaseMouseCapture();
            _dragging = false;
            if (!_moved) TapPet();
            RememberPosition();
        };
        _win.MouseMove += (_, e) =>
        {
            if (!_dragging) return;
            var now = _win.PointToScreen(e.GetPosition(_win));
            var dx = now.X - _downScreen.X;
            var dy = now.Y - _downScreen.Y;
            if (Math.Abs(dx) + Math.Abs(dy) > 3) _moved = true;
            _win.Left = _downLeft + dx;
            _win.Top = _downTop + dy;
        };
        _win.MouseRightButtonUp += (_, e) => ShowMenu();
        _win.LocationChanged += (_, _) => _bubble.Follow(HeadAnchorScreen());
        _win.Loaded += (_, _) =>
        {
            var wa = SystemParameters.WorkArea;
            _win.Left = wa.Left + wa.Width / 2 - _win.Width / 2;
            _win.Top = wa.Top + wa.Height - _win.Height - 40;
        };
        _win.Show();
    }

    /// 只有身体那一圈能点，其它地方点穿到后面的窗口
    IntPtr HitTest(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
    {
        if (msg != 0x0084) return IntPtr.Zero;   // WM_NCHITTEST
        var lp = lParam.ToInt64();
        int sx = (short)(lp & 0xFFFF);
        int sy = (short)((lp >> 16) & 0xFFFF);
        var pt = _win.PointFromScreen(new Point(sx, sy));
        var ds = _canvas.DrawScale;
        var dx = (pt.X / ds - PetCanvas.W / 2) / 30.4;
        var dy = (pt.Y / ds - (PetCanvas.GroundY - 30)) / 31.4;
        if (dx * dx + dy * dy > 1.1) { handled = true; return new IntPtr(-1); }   // HTTRANSPARENT
        return IntPtr.Zero;
    }

    double UiScale()
    {
        var stored = _diary.UiScaleStored;
        if (stored > 0) return Compat.Clamp(stored, 0.6, 2.0);
        var h = SystemParameters.PrimaryScreenHeight;
        return Compat.Clamp(h / 1080.0, 0.9, 1.35);
    }

    public Point HeadAnchorScreen()
    {
        var a = _canvas.HeadAnchor();
        return _win.PointToScreen(a);
    }


    // ───────────── 动画 ─────────────

    void StartAnimation()
    {
        var last = DateTime.UtcNow;
        CompositionTarget.Rendering += (_, _) =>
        {
            var now = DateTime.UtcNow;
            var dt = (now - last).TotalSeconds;
            last = now;
            if (dt > 0.1) dt = 0.1;
            Tick(dt);
        };
    }

    void Tick(double dt)
    {
        _breathT += dt;

        if (_canvas.ExprHold > 0)
        {
            _canvas.ExprHold -= dt;
            if (_canvas.ExprHold <= 0) _canvas.Expr = "calm";
        }

        _blinkT -= dt;
        if (_blinkT <= 0) { _blink = 1.0; _blinkT = Compat.Rng.Next(20, 60) / 10.0; }
        _blink = Math.Max(0, _blink - dt * 7.0);

        _canvas.Blink = _blink;
        _canvas.Breath = _breathT * 1.7;
        _canvas.InvalidateVisual();
    }

    public void SetExpression(string e, double hold = 6)
    {
        var all = new[] { "calm", "happy", "sleepy", "shy", "sad", "curious", "look", "wink" };
        _canvas.Expr = Array.IndexOf(all, e) >= 0 ? e : "calm";
        _canvas.ExprHold = hold;
    }

    public void Say(string key, string? str = null, double seconds = 6)
    {
        if (_diary.Quiet || _cardOpen || _settingsOpen) return;
        var one = Story.Pick(key);
        var t = one.GetValueOrDefault("t", "");
        if (string.IsNullOrEmpty(t)) return;
        if (str != null) t = t.Replace("%s", str);
        SetExpression(one.GetValueOrDefault("e", "calm"), 5);
        _bubble.Show(t, HeadAnchorScreen(), seconds);
    }

    // ───────────── 溜达 ─────────────

    void ScheduleWander()
    {
        _wanderTimer?.Stop();
        if (!_diary.Wander) { _wanderTimer = null; return; }
        _wanderTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(Compat.Rng.Next(9, 23)) };
        _wanderTimer.Tick += (_, _) => { _wanderTimer?.Stop(); WanderStep(); ScheduleWander(); };
        _wanderTimer.Start();
    }

    double _walkTarget;
    DispatcherTimer? _walkTimer;

    void WanderStep()
    {
        if (!_diary.Wander || _walkTimer != null || _cardOpen || _settingsOpen) return;
        var wa = SystemParameters.WorkArea;
        var span = 300.0;
        var lo = Math.Max(wa.Left + 20, _homeX - span);
        var hi = Math.Min(wa.Right - _win.Width - 20, _homeX + span);
        if (hi <= lo) { lo = wa.Left + 20; hi = wa.Right - _win.Width - 20; }
        if (hi <= lo) return;
        var target = lo + Compat.Rng.NextDouble() * (hi - lo);
        if (Math.Abs(target - _win.Left) < 12) return;
        _walkTarget = target;
        var dir = target > _win.Left ? 2 : -2;
        _walkTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(16) };
        _walkTimer.Tick += (_, _) =>
        {
            if (_walkTimer == null) return;
            _win.Left += dir;
            if ((dir > 0 && _win.Left >= _walkTarget) || (dir < 0 && _win.Left <= _walkTarget))
            {
                _win.Left = _walkTarget;
                _walkTimer.Stop();
                _walkTimer = null;
                RememberPosition();
            }
        };
        _walkTimer.Start();
    }

    public void ApplyWander()
    {
        if (_diary.Wander) { ScheduleWander(); WanderStep(); }
        else
        {
            _wanderTimer?.Stop(); _wanderTimer = null;
            _walkTimer?.Stop(); _walkTimer = null;
        }
    }

    // ───────────── 说话节奏 ─────────────

    void ScheduleSpeak(double first)
    {
        _speakTimer?.Stop();
        _speakTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(first) };
        _speakTimer.Tick += (_, _) =>
        {
            _speakTimer?.Stop();
            SpeakRandomly();
            ScheduleSpeak(Compat.Rng.Next(240, 420));
        };
        _speakTimer.Start();
    }

    public void SpeakRandomly()
    {
        if (_diary.Quiet || _cardOpen || _settingsOpen) return;
        var one = Story.Pick(Story.Slot(DateTime.Now.Hour));
        var t = one.GetValueOrDefault("t", "");
        if (t.Length == 0) return;
        SetExpression(one.GetValueOrDefault("e", "calm"), 8);
        _bubble.Show(t, HeadAnchorScreen(), 8);
    }

    // ───────────── 日记 ─────────────

    void ScheduleEntries(double first)
    {
        _entryTimer?.Stop();
        _entryTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(first) };
        _entryTimer.Tick += (_, _) =>
        {
            _entryTimer?.Stop();
            WriteEntry();
            ScheduleEntries(Compat.Rng.Next(2400, 3600));
        };
        _entryTimer.Start();
    }

    void WriteEntry()
    {
        _diary.EnsureToday();
        var hour = DateTime.Now.Hour;
        if (hour < 7) return;
        var list = Story.EntriesForNow(hour, _diary.Days);
        var written = _diary.Entries().Select(e => e.GetValueOrDefault("text")?.ToString() ?? "").ToHashSet();
        foreach (var one in list)
        {
            var t = one.GetValueOrDefault("t", "");
            if (t.Length == 0 || written.Contains(t)) continue;
            _diary.AddEntry(t, one.GetValueOrDefault("e", "calm"));
            break;
        }
        _canvas.Badge = (int)_diary.Unread;
        _canvas.InvalidateVisual();
    }

    // ───────────── 问候 ─────────────

    static double GapHours(double seen)
    {
        if (seen <= 0) return 0;
        var gap = Diary.Now() - seen;
        if (gap <= 0 || gap > 400 * 24 * 3600) return 0;
        return gap / 3600;
    }

    void GreetOnLaunch(double gapHours)
    {
        if (_diary.Days <= 1)
        {
            Say("first_day", seconds: 9);
            return;
        }
        if (gapHours >= 48)
        {
            var one = Story.AbsenceLine(gapHours);
            var t = one.GetValueOrDefault("t", "");
            if (t.Length > 0)
            {
                if (!_diary.Quiet)
                {
                    SetExpression(one.GetValueOrDefault("e", "calm"), 9);
                    _bubble.Show(t, HeadAnchorScreen(), 10);
                }
                _diary.AddEntry(t, one.GetValueOrDefault("e", "calm"));
            }
            return;
        }
        Say("greet_" + Story.Slot(DateTime.Now.Hour), seconds: 8);
    }

    // ───────────── 久坐/离开 ─────────────

    Point? _hiddenHome;

    void StartIdleWatch()
    {
        _idleTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(60) };
        _idleTimer.Tick += (_, _) =>
        {
            _diary.LastSeen = Diary.Now();
            var idle = IdleSeconds();
            var wa = SystemParameters.WorkArea;
            if (idle > 1500 && _hiddenHome == null && !_cardOpen && !_settingsOpen)
            {
                _hiddenHome = new Point(_win.Left, _win.Top);
                _win.Left = wa.Right - _win.Width - 8;
                _win.Top = wa.Bottom - _win.Height - 22;
                Say("hide", seconds: 6);
            }
            else if (idle < 60 && _hiddenHome is Point home)
            {
                _win.Left = home.X;
                _win.Top = home.Y;
                _hiddenHome = null;
            }
        };
        _idleTimer.Start();
    }

    void RememberPosition()
    {
        _homeX = _win.Left;
    }

    // ───────────── 交互 ─────────────

    public void OnHeadPat()
    {
        var one = Story.Pick("pet_head");
        if (one.Count == 0) one = Story.Pick("idle");
        SetExpression(one.GetValueOrDefault("e", "happy"), 5);
        _bubble.Show(one.GetValueOrDefault("t", Lang.T("fallback.here")), HeadAnchorScreen(), 5);
    }

    public void TapPet()
    {
        if (_diary.Unread > 0)
        {
            var one = Story.Pick("unread");
            var raw = one.GetValueOrDefault("t", Lang.T("fallback.diary"));
            _bubble.Show(Story.Fill(raw, (int)_diary.Unread), HeadAnchorScreen(), 6);
            SetExpression("shy", 4);
        }
        else OnHeadPat();
    }

    public void ShowMenu()
    {
        var menu = new System.Windows.Controls.ContextMenu();
        void Add(string header, Action act)
        {
            var item = new System.Windows.Controls.MenuItem { Header = header };
            item.Click += (_, _) => act();
            menu.Items.Add(item);
        }
        Add(Lang.T("menu.pat"), OnHeadPat);
        Add(Lang.T("menu.speak"), SpeakRandomly);
        Add(_diary.Unread > 0 ? Lang.T("menu.diaryUnread", (int)_diary.Unread) : Lang.T("menu.diary"), OpenCard);
        Add(Lang.T("menu.reply"), OpenReply);
        Add(Lang.T(string.IsNullOrEmpty(_diary.Name) ? "menu.name" : "menu.rename"), AskName);
        Add(Lang.T(_diary.Wander ? "menu.stay" : "menu.wander"), () =>
        {
            _diary.Wander = !_diary.Wander;
            ApplyWander();
            if (!_diary.Wander) Say("stay");
        });
        Add(Lang.T("menu.settings"), OpenSettings);
        menu.Items.Add(new System.Windows.Controls.Separator());
        Add(Lang.T("menu.quit"), () => { WillTerminate(); Application.Current.Shutdown(); });
        menu.PlacementTarget = _win;
        menu.IsOpen = true;
    }

    public void OpenCard()
    {
        _cardOpen = true;
        _bubble.Hide();
        _card.Show(HeadAnchorScreen(), this);
    }

    public void CloseCard()
    {
        _cardOpen = false;
        _card.Hide();
        if (Compat.Rng.NextDouble() < 0.35) Say("diary_ack", seconds: 5);
    }

    public void OpenReply()
    {
        _card.Hide(); _cardOpen = false; _bubble.Hide();
        Reply.Show(HeadAnchorScreen(), text =>
        {
            _diary.AddEntry(text, "shy");
            SetExpression("shy", 6);
            _bubble.Show(Lang.T("fallback.ack"), HeadAnchorScreen(), 6);
        });
    }

    public void OpenSettings()
    {
        if (_settingsOpen) { Settings.Hide(); _settingsOpen = false; return; }
        _card.Hide(); _cardOpen = false; _bubble.Hide();
        _settingsOpen = true;
        Settings.Show(HeadAnchorScreen(), this, () => { _settingsOpen = false; });
    }

    void AskName()
    {
        var dlg = new NameWindow(_diary.Name) { Owner = _win };
        if (dlg.ShowDialog() == true && !string.IsNullOrEmpty(dlg.Result))
        {
            _diary.Name = dlg.Result!.Length > 8 ? dlg.Result!.Substring(0, 8) : dlg.Result;
            SetExpression("happy", 5);
            Say("named", _diary.Name, 8);
        }
    }

    /// 改大小：脚底不动，只把画布缩放
    public void ApplyScale(double s)
    {
        var oldW = _win.Width;
        var oldH = _win.Height;
        var newW = PetCanvas.W * s * PetCanvas.ArtScale;
        var newH = PetCanvas.H * s * PetCanvas.ArtScale;
        _canvas.UiScale = s;
        _canvas.InvalidateVisual();
        _win.Width = newW;
        _win.Height = newH;
        _win.Left += (oldW - newW) / 2;
        _win.Top += oldH - newH;          // 脚踩在原来的地面上
        RememberPosition();
        if (_settingsOpen) { Settings.Hide(); _settingsOpen = false; OpenSettings(); }
    }

    public void SetOnTop(bool onTop) => _win.Topmost = onTop;

    public void RefreshSkin()
    {
        Skin.ResetCache();
        _canvas.Skin = Skin.Current();
        _canvas.InvalidateVisual();
    }

    public void WillTerminate()
    {
        try { _diary.LastSeen = Diary.Now(); } catch { }
    }
}
