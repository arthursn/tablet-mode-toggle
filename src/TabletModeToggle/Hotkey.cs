using System;
using System.Windows.Input;

namespace TabletModeToggle;

[Flags]
internal enum Mods : uint { None = 0, Alt = 1, Ctrl = 2, Shift = 4, Win = 8 }

internal sealed record Hotkey(Mods Modifiers, Key Key)
{
    public override string ToString()
    {
        var parts = new System.Collections.Generic.List<string>();
        if (Modifiers.HasFlag(Mods.Ctrl)) parts.Add("Ctrl");
        if (Modifiers.HasFlag(Mods.Alt)) parts.Add("Alt");
        if (Modifiers.HasFlag(Mods.Shift)) parts.Add("Shift");
        if (Modifiers.HasFlag(Mods.Win)) parts.Add("Win");
        parts.Add(Key.ToString());
        return string.Join("+", parts);
    }

    public static Hotkey? Parse(string? text)
    {
        if (string.IsNullOrWhiteSpace(text)) return null;
        var mods = Mods.None;
        Key? key = null;
        foreach (var raw in text.Split('+', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries))
        {
            switch (raw.ToLowerInvariant())
            {
                case "ctrl": mods |= Mods.Ctrl; break;
                case "alt": mods |= Mods.Alt; break;
                case "shift": mods |= Mods.Shift; break;
                case "win": mods |= Mods.Win; break;
                default:
                    if (!Enum.TryParse<Key>(raw, true, out var k)) return null;
                    key = k; break;
            }
        }
        return key is { } kk && mods != Mods.None ? new Hotkey(mods, kk) : null;
    }
}
