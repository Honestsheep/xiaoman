using System;
using System.Windows;
using System.Windows.Media;

namespace XiaoMan;

/// 团子本体：纯矢量手绘，几何和 macOS 版一一对应。
/// 画布 170×200，地面 y=172，身体中心 (85, 142+bob)
sealed class PetCanvas : FrameworkElement
{
    public const double W = 170;
    public const double H = 200;
    public const double GroundY = 172;
    public const double ArtScale = 0.6;

    public Skin Skin = Skin.Default;
    public string Expr = "calm";
    public double ExprHold;
    public double Blink;
    public int Badge;
    public double UiScale = 1.0;

    /// 呼吸相位：老版那种原地蹲起，脚不动
    public double Breath;

    public double DrawScale => UiScale * ArtScale;

    protected override void OnRender(DrawingContext dc)
    {
        base.OnRender(dc);

        var s = DrawScale;
        dc.PushTransform(new ScaleTransform(s, s));

        var p = new Point(W / 2, GroundY - 30 + Math.Sin(Breath) * 0.4);

        // 皮肤给了这个表情的图，就直接贴图（其余矢量部件跳过）
        var img = Skin.ImageOf(Expr);
        if (img != null)
        {
            var w = Skin.ImageSize * 0.62;
            var h = Skin.ImageSize * 0.62;
            dc.DrawImage(img, new Rect(p.X - w / 2 + Skin.ImageShift.X, GroundY - h + Skin.ImageShift.Y, w, h));
            dc.Pop();
            return;
        }

        // 影子
        dc.DrawEllipse(New(Colors.Black, 0.14), null, new Point(W / 2, GroundY + 1), 30, 7.2);

        if (Badge > 0)
        {
            var bx = W / 2 + 26;
            var by = GroundY - 84;
            dc.DrawEllipse(New(Color.FromRgb(0xde, 0x87, 0x75), 1), null, new Point(bx, by), 7, 7);
            DrawText(dc, Math.Min(Badge, 9).ToString(), bx, by, 8, Colors.White);
        }

        // 蹲起：以脚底为锚点纵向压缩
        var ph = Math.Sin(Breath);
        var anchorY = GroundY + 1.4;
        dc.PushTransform(new TranslateTransform(p.X, anchorY));
        dc.PushTransform(new ScaleTransform(1.0 - ph * 0.008, 1.0 + ph * 0.020));
        dc.PushTransform(new TranslateTransform(-p.X, -anchorY));

        DrawFeet(dc, p);
        DrawTailAndEars(dc, p);
        DrawBody(dc, p);
        DrawHeadwear(dc, p);
        if (Skin.Ears == "none" && Skin.Hair == "none") DrawLeaf(dc, p);
        DrawCheeks(dc, p);
        if (Skin.Ears == "cat") DrawWhiskers(dc, p);
        DrawEyes(dc, p);
        DrawMouth(dc, p);

        dc.Pop(); dc.Pop(); dc.Pop();
        dc.Pop();
    }

    static readonly FontFamily UiFont = new("Microsoft YaHei UI, Segoe UI");

    void DrawText(DrawingContext dc, string s, double x, double y, double size, Color c)
    {
        var text = new FormattedText(s, System.Globalization.CultureInfo.CurrentCulture,
            FlowDirection.LeftToRight, new Typeface(UiFont, FontStyles.Normal, FontWeights.Normal, FontStretches.Normal),
            size, New(c, 1), 1.25);
        dc.DrawText(text, new Point(x - text.Width / 2, y - text.Height / 2));
    }

    void DrawFeet(DrawingContext dc, Point p)
    {
        foreach (var sx in new[] { -1.0, 1.0 })
        {
            var c = new Point(p.X + 13.0 * sx, p.Y + 28);
            dc.DrawEllipse(New(Skin.BodyEdge, 1), null, c, 6.4, 6.4);
            dc.DrawEllipse(New(Skin.Body, 1), null, c, 4.9, 4.9);
        }
    }

    void DrawTailAndEars(DrawingContext dc, Point p)
    {
        if (Skin.Ears == "cat")
        {
            var tp = new StreamGeometry();
            using (var ctx = tp.Open())
            {
                ctx.BeginFigure(new Point(p.X + 18, p.Y + 24), false, false);
                ctx.QuadraticBezierTo(new Point(p.X + 38, p.Y + 18), new Point(p.X + 31, p.Y - 2), true, false);
            }
            dc.DrawGeometry(null, new Pen(New(Skin.BodyEdge, 1), 8.6) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }, tp);
            dc.DrawGeometry(null, new Pen(New(Skin.Body, 1), 6.0) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round }, tp);

            foreach (var sx in new[] { -1.0, 1.0 })
            {
                Poly(dc, Skin.BodyEdge, (17 * sx, -19), (27 * sx, -47), (3 * sx, -27), p);
                Poly(dc, Skin.Body, (15 * sx, -20), (23 * sx, -41), (6 * sx, -27), p);
                Poly(dc, Skin.EarIn, (13 * sx, -21), (19 * sx, -34), (9 * sx, -26), p);
            }
        }
        else if (Skin.Ears == "dog")
        {
            foreach (var sx in new[] { -1.0, 1.0 })
            {
                var c = new Point(p.X + 27 * sx, p.Y - 12);
                Rot(dc, c, -0.45 * sx * 180 / Math.PI, () =>
                {
                    dc.DrawEllipse(New(Skin.BodyEdge, 1), null, c, 9.3, 17.2);
                    dc.DrawEllipse(New(Skin.EarIn, 1), null, c, 8.1, 14.9);
                });
            }
        }
    }

    void DrawBody(DrawingContext dc, Point p)
    {
        dc.DrawEllipse(New(Skin.BodyEdge, 1), null, p, 30.4, 31.4);
        dc.DrawEllipse(New(Skin.Body, 1), null, p, 29.2, 30.2);

        // 底部柔和暗部
        var clip = new RectangleGeometry(new Rect(p.X - 29.2, p.Y - 30.2, 58.4, 60.4));
        dc.PushClip(clip);
        var shade = Skin.BodyShade;
        var g = new LinearGradientBrush(
            Color.FromArgb(0, shade.R, shade.G, shade.B),
            Color.FromArgb((byte)Math.Round(0.85 * 255), shade.R, shade.G, shade.B),
            new Point(0, 0.4), new Point(0, 1));
        dc.DrawRectangle(g, null, new Rect(p.X - 30, p.Y - 4, 60, 36));
        dc.Pop();
    }

    void DrawHeadwear(DrawingContext dc, Point p)
    {
        if (Skin.Hair == "twintail")
        {
            Arc(dc, p, 21.0, Math.PI * 1.33, Math.PI * 1.67, 4.4, Skin.HairColor);
            Arc(dc, p, 23.4, Math.PI * 1.33, Math.PI * 1.67, 1.4, Dark(Skin.HairColor, 0.22));
            foreach (var sx in new[] { -1.0, 1.0 })
            {
                var c = new Point(p.X + 25 * sx, p.Y - 1);
                Poly(dc, Skin.EarIn, (c.X, c.Y), (c.X + 6 * sx, c.Y - 4.5), (c.X + 6 * sx, c.Y + 4.5), p, absolute: true);
                Poly(dc, Skin.EarIn, (c.X, c.Y), (c.X - 4 * sx, c.Y - 4), (c.X - 4 * sx, c.Y + 4), p, absolute: true);
            }
        }
        else if (Skin.Hair == "bob")
        {
            var r = 30.5;
            var a0 = Math.PI * 1.083;
            var a1 = Math.PI * 1.917;
            var left = new Point(p.X + r * Math.Cos(a0), p.Y + r * Math.Sin(a0));
            var right = new Point(p.X + r * Math.Cos(a1), p.Y + r * Math.Sin(a1));
            var fr = right.Y;
            var path = new StreamGeometry();
            using (var ctx = path.Open())
            {
                ctx.BeginFigure(left, true, true);
                ctx.ArcTo(new Point(p.X + r * Math.Cos(a1), p.Y + r * Math.Sin(a1)), new Size(r, r), 0, true, SweepDirection.Clockwise, false, true);
                ctx.QuadraticBezierTo(new Point(p.X + 23.0, fr + 3.0), new Point(p.X + 18, fr + 0.4), true, false);
                ctx.QuadraticBezierTo(new Point(p.X + 13.5, fr - 1.0), new Point(p.X + 9, fr - 2.8), true, false);
                ctx.QuadraticBezierTo(new Point(p.X + 4.5, fr + 2.0), new Point(p.X, fr + 0.2), true, false);
                ctx.QuadraticBezierTo(new Point(p.X - 4.5, fr + 2.0), new Point(p.X - 9, fr - 2.8), true, false);
                ctx.QuadraticBezierTo(new Point(p.X - 13.5, fr - 1.0), new Point(p.X - 18, fr + 0.4), true, false);
                ctx.QuadraticBezierTo(new Point(p.X - 23.0, fr + 3.0), left, true, false);
            }
            dc.DrawGeometry(New(Skin.HairColor, 1), new Pen(New(Dark(Skin.HairColor, 0.18), 1), 1.0), path);
            Arc(dc, p, 24.0, Math.PI * 1.18, Math.PI * 1.42, 2.6, Light(Skin.HairColor, 0.42));
        }
    }

    void DrawLeaf(DrawingContext dc, Point p)
    {
        var stem = new Pen(New(Skin.LeafDark, 1), 2.4) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round };
        dc.DrawLine(stem, new Point(p.X + 0.2, p.Y - 29.0), new Point(p.X + 1.6, p.Y - 32.5));
        Ellipse(dc, new Point(p.X + 8.8, p.Y - 38.6), 12.6, 6.7, -0.78, Skin.LeafDark);
        Ellipse(dc, new Point(p.X + 8.3, p.Y - 39.0), 11.2, 5.7, -0.78, Skin.Leaf);
    }

    void DrawWhiskers(DrawingContext dc, Point p)
    {
        var c = New(Light(Skin.Ink, 0.55), 0.5);
        var pen = new Pen(c, 1.0);
        foreach (var sx in new[] { -1.0, 1.0 })
        {
            dc.DrawLine(pen, new Point(p.X + 21 * sx, p.Y + 5), new Point(p.X + 29 * sx, p.Y + 3.5));
            dc.DrawLine(pen, new Point(p.X + 21 * sx, p.Y + 10), new Point(p.X + 29 * sx, p.Y + 11.5));
        }
    }

    void DrawCheeks(DrawingContext dc, Point p)
    {
        var a = Expr == "shy" ? Math.Min(1, Skin.CheekAlpha + 0.35)
               : Expr == "happy" ? Skin.CheekAlpha + 0.1
               : Skin.CheekAlpha;
        var c = New(Skin.Cheek, a);
        dc.DrawEllipse(c, null, new Point(p.X - 15, p.Y + 11), 5.7, 5.7);
        dc.DrawEllipse(c, null, new Point(p.X + 15, p.Y + 11), 5.7, 5.7);
    }

    void DrawEyes(DrawingContext dc, Point p)
    {
        var e = Expr;
        var lx = p.X - 9.6;
        var rx = p.X + 9.6;
        var ey = p.Y + 3.5;
        var white = New(Colors.White, 0.9);
        var ink = New(Skin.Ink, 1);

        switch (e)
        {
            case "happy":
                Arc(dc, new Point(lx, ey + 2), 5.4, Math.PI * 1.08, Math.PI * 1.92, 2.0, Skin.Ink);
                Arc(dc, new Point(rx, ey + 2), 5.4, Math.PI * 1.08, Math.PI * 1.92, 2.0, Skin.Ink);
                break;
            case "sleepy":
            case "wink":
                Arc(dc, new Point(lx, ey - 1), 4.6, Math.PI * 0.12, Math.PI * 0.88, 1.7, Skin.Ink);
                Arc(dc, new Point(rx, ey - 1), 4.6, Math.PI * 0.12, Math.PI * 0.88, 1.7, Skin.Ink);
                if (e == "wink")
                {
                    dc.DrawEllipse(ink, null, new Point(lx, ey), 4, 4);
                    dc.DrawEllipse(white, null, new Point(lx - 0.3, ey + 1.2), 1.3, 1.3);
                }
                break;
            case "sad":
                dc.DrawEllipse(ink, null, new Point(lx, ey + 1), 4.2, 3.0);
                dc.DrawEllipse(ink, null, new Point(rx, ey + 1), 4.2, 3.0);
                Line(dc, new Point(lx - 5, ey - 5), new Point(lx + 4, ey - 8.5), 1.5, Skin.Ink);
                Line(dc, new Point(rx + 5, ey - 5), new Point(rx - 4, ey - 8.5), 1.5, Skin.Ink);
                break;
            case "curious":
                dc.DrawEllipse(ink, null, new Point(lx, ey), 4.8, 4.8);
                dc.DrawEllipse(ink, null, new Point(rx, ey - 0.5), 4.2, 4.2);
                dc.DrawEllipse(white, null, new Point(lx, ey), 1.7, 1.7);
                dc.DrawEllipse(white, null, new Point(rx, ey - 0.5), 1.5, 1.5);
                break;
            case "shy":
                dc.DrawEllipse(ink, null, new Point(lx, ey), 4.0, 4.0);
                dc.DrawEllipse(ink, null, new Point(rx, ey), 4.0, 4.0);
                dc.DrawEllipse(New(Colors.White, 0.85), null, new Point(lx - 0.8, ey + 1.6), 1.5, 1.5);
                dc.DrawEllipse(New(Colors.White, 0.85), null, new Point(rx - 0.8, ey + 1.6), 1.5, 1.5);
                break;
            case "look":
                dc.DrawEllipse(ink, null, new Point(lx, ey), 4.2, 2.6);
                dc.DrawEllipse(ink, null, new Point(rx, ey), 4.2, 2.6);
                dc.DrawEllipse(New(Colors.White, 0.8), null, new Point(lx + 2.8, ey + 0.4), 1.4, 1.4);
                dc.DrawEllipse(New(Colors.White, 0.8), null, new Point(rx + 2.8, ey + 0.4), 1.4, 1.4);
                Line(dc, new Point(lx - 5, ey - 3.4), new Point(lx + 5, ey - 3.4), 1.2, Skin.Ink);
                Line(dc, new Point(rx - 5, ey - 3.4), new Point(rx + 5, ey - 3.4), 1.2, Skin.Ink);
                break;
            default:
                if (Blink > 0.6)
                {
                    Arc(dc, new Point(lx, ey + 1), 5.0, Math.PI * 1.12, Math.PI * 1.88, 1.9, Skin.Ink);
                    Arc(dc, new Point(rx, ey + 1), 5.0, Math.PI * 1.12, Math.PI * 1.88, 1.9, Skin.Ink);
                }
                else
                {
                    var sy = Math.Max(0.18, 1.0 - Blink);
                    dc.DrawEllipse(ink, null, new Point(lx, ey), 4.5, 5.0 * sy);
                    dc.DrawEllipse(ink, null, new Point(rx, ey), 4.5, 5.0 * sy);
                    dc.DrawEllipse(white, null, new Point(lx - 0.6, ey + 1.6), 1.8, 1.8);
                    dc.DrawEllipse(white, null, new Point(rx - 0.6, ey + 1.6), 1.8, 1.8);
                }
                break;
        }
    }

    void DrawMouth(DrawingContext dc, Point p)
    {
        var my = p.Y + 16;
        switch (Expr)
        {
            case "happy":
                Arc(dc, new Point(p.X, my - 1), 5.6, Math.PI * 0.14, Math.PI * 0.86, 1.6, Skin.Ink);
                break;
            case "sad":
                Arc(dc, new Point(p.X, my + 4), 5.0, Math.PI * 1.18, Math.PI * 1.82, 1.5, Skin.Ink);
                break;
            case "sleepy":
                dc.DrawEllipse(New(Skin.Ink, 0.7), null, new Point(p.X, my), 2.2, 2.8);
                break;
            case "curious":
                dc.DrawEllipse(New(Skin.Ink, 0.7), null, new Point(p.X, my), 2.2, 2.8);
                break;
            case "shy":
                Line(dc, new Point(p.X - 3.2, my), new Point(p.X + 3.2, my), 1.3, Skin.Ink);
                break;
            case "look":
                Line(dc, new Point(p.X - 3.6, my), new Point(p.X + 3.6, my), 1.2, Skin.Ink);
                break;
            default:
                Arc(dc, new Point(p.X, my - 1.8), 4.8, Math.PI * 0.22, Math.PI * 0.78, 1.3, Skin.Ink);
                break;
        }
    }

    // ───────────── 小工具 ─────────────

    static SolidColorBrush New(Color c, double a)
    {
        var alpha = a < 0 ? 0 : a > 1 ? 1 : a;
        var b = new SolidColorBrush(Color.FromArgb((byte)Math.Round(alpha * 255), c.R, c.G, c.B));
        b.Freeze();
        return b;
    }

    static byte Clip255(double v) => (byte)Math.Max(0, Math.Min(255, v));

    static Color Dark(Color c, double f) => Color.FromRgb(Clip255(c.R * (1 - f)), Clip255(c.G * (1 - f)), Clip255(c.B * (1 - f)));

    static Color Light(Color c, double f) => Color.FromRgb(Clip255(c.R + (255 - c.R) * f), Clip255(c.G + (255 - c.G) * f), Clip255(c.B + (255 - c.B) * f));

    void Ellipse(DrawingContext dc, Point c, double rx, double ry, double rotRad, Color color)
    {
        var deg = rotRad * 180 / Math.PI;
        if (Math.Abs(deg) < 0.01) { dc.DrawEllipse(New(color, 1), null, c, rx, ry); return; }
        dc.PushTransform(new RotateTransform(deg, c.X, c.Y));
        dc.DrawEllipse(New(color, 1), null, c, rx, ry);
        dc.Pop();
    }

    void Arc(DrawingContext dc, Point center, double r, double a0, double a1, double width, Color color)
    {
        var p0 = new Point(center.X + r * Math.Cos(a0), center.Y + r * Math.Sin(a0));
        var p1 = new Point(center.X + r * Math.Cos(a1), center.Y + r * Math.Sin(a1));
        var g = new StreamGeometry();
        using (var ctx = g.Open())
        {
            ctx.BeginFigure(p0, false, false);
            ctx.ArcTo(p1, new Size(r, r), 0, false, SweepDirection.Clockwise, true, false);
        }
        var pen = new Pen(New(color, 1), width) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round };
        dc.DrawGeometry(null, pen, g);
    }

    void Line(DrawingContext dc, Point a, Point b, double w, Color c)
    {
        var pen = new Pen(New(c, 1), w) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round };
        dc.DrawLine(pen, a, b);
    }

    void Poly(DrawingContext dc, Color color, (double dx, double dy) a, (double dx, double dy) b, (double dx, double dy) c, Point p, bool absolute = false)
    {
        var pts = absolute
            ? new[] { new Point(a.dx, a.dy), new Point(b.dx, b.dy), new Point(c.dx, c.dy) }
            : new[] { new Point(p.X + a.dx, p.Y + a.dy), new Point(p.X + b.dx, p.Y + b.dy), new Point(p.X + c.dx, p.Y + c.dy) };
        var g = new StreamGeometry();
        using (var ctx = g.Open()) { ctx.BeginFigure(pts[0], true, true); ctx.LineTo(pts[1], true, false); ctx.LineTo(pts[2], true, false); }
        dc.DrawGeometry(New(color, 1), null, g);
    }

    void Rot(DrawingContext dc, Point c, double deg, Action body)
    {
        dc.PushTransform(new RotateTransform(deg, c.X, c.Y));
        body();
        dc.Pop();
    }

    public Point HeadAnchor() => new(W / 2 * DrawScale, (GroundY - 82) * DrawScale);
}
