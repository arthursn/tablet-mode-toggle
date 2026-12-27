using System;
using System.Runtime.InteropServices;
using System.Windows.Input;
using System.Windows.Interop;

namespace TabletModeToggle;

/// <summary>Global hotkey via RegisterHotKey on a hidden message-only window.</summary>
internal sealed class HotkeyManager : IDisposable
{
    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool RegisterHotKey(IntPtr hWnd, int id, uint mods, uint vk);
    [DllImport("user32.dll")]
    private static extern bool UnregisterHotKey(IntPtr hWnd, int id);

    private const int WM_HOTKEY = 0x0312;
    private const uint MOD_NOREPEAT = 0x4000;
    private const int Id = 0x7A01;

    private readonly HwndSource _source;
    private bool _registered;

    public event Action? Pressed;

    public HotkeyManager()
    {
        // HWND_MESSAGE parent (-3) makes it a message-only window.
        _source = new HwndSource(new HwndSourceParameters("TabletModeToggleHotkey") { ParentWindow = (IntPtr)(-3) });
        _source.AddHook(WndProc);
    }

    /// <summary>Replaces the current registration. On failure the previous one is kept.</summary>
    public bool TryRegister(Hotkey hotkey, out string? error)
    {
        var old = _registered;
        if (old) UnregisterHotKey(_source.Handle, Id);
        int vk = KeyInterop.VirtualKeyFromKey(hotkey.Key);
        if (RegisterHotKey(_source.Handle, Id, (uint)hotkey.Modifiers | MOD_NOREPEAT, (uint)vk))
        {
            _registered = true; error = null; return true;
        }
        int code = Marshal.GetLastWin32Error();
        _registered = false;
        error = code == 1409 ? "That shortcut is already used by another app or by Windows."
                             : $"Could not register shortcut (error {code}).";
        return false;
    }

    /// <summary>Remembers what was registered so a failed change can be rolled back.</summary>
    public bool TryChange(Hotkey? previous, Hotkey next, out string? error)
    {
        if (TryRegister(next, out error)) return true;
        if (previous != null) TryRegister(previous, out _);
        return false;
    }

    private IntPtr WndProc(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
    {
        if (msg == WM_HOTKEY && wParam.ToInt32() == Id) { handled = true; Pressed?.Invoke(); }
        return IntPtr.Zero;
    }

    public void Dispose()
    {
        if (_registered) UnregisterHotKey(_source.Handle, Id);
        _source.Dispose();
    }
}
