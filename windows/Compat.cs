using System;
using System.Collections.Generic;

namespace XiaoMan;

/// net48 里没有的那几个小工具（Math.Clamp / Random.Shared / TickCount64 / GetValueOrDefault），自己补上
static class Compat
{
    public static double Clamp(double v, double lo, double hi) => v < lo ? lo : v > hi ? hi : v;
    public static int Clamp(int v, int lo, int hi) => v < lo ? lo : v > hi ? hi : v;

    public static readonly Random Rng = new();

    /// TickCount 是 int 会回绕，按无符号差值算才准
    public static double TickSeconds(uint since)
    {
        var now = unchecked((uint)Environment.TickCount);
        return unchecked(now - since) / 1000.0;
    }
}

static class DictionaryExt
{
    public static TValue? GetValueOrDefault<TKey, TValue>(this Dictionary<TKey, TValue> d, TKey key, TValue? def = default)
        where TKey : notnull
        => d.TryGetValue(key, out var v) ? v : def;
}
