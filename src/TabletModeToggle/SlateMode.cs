using System;
using System.Management;
using System.Runtime.InteropServices;
using Microsoft.Win32;

namespace TabletModeToggle;

/// <summary>Reads/writes ConvertibleSlateMode (0 = tablet, 1 = desktop) and tells Explorer.</summary>
internal static class SlateMode
{
    public const string KeyPath = @"SYSTEM\CurrentControlSet\Control\PriorityControl";
    public const string ValueName = "ConvertibleSlateMode";

    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint msg, UIntPtr wParam,
        string lParam, uint flags, uint timeout, out UIntPtr result);

    public static int? Get()
    {
        using var key = Registry.LocalMachine.OpenSubKey(KeyPath);
        return key?.GetValue(ValueName) as int?;
    }

    public static void Set(int value)
    {
        using (var key = Registry.LocalMachine.OpenSubKey(KeyPath, true)
               ?? throw new InvalidOperationException("PriorityControl key not found."))
        {
            key.SetValue(ValueName, value, RegistryValueKind.DWord);
        }
        Broadcast();
    }

    public static void Broadcast()
    {
        // HWND_BROADCAST, WM_SETTINGCHANGE, SMTO_ABORTIFHUNG
        SendMessageTimeout((IntPtr)0xffff, 0x1A, UIntPtr.Zero, ValueName, 2, 1000, out _);
    }

    public static bool IsTypeCoverPresent()
    {
        try
        {
            using var s = new ManagementObjectSearcher(
                "SELECT Name FROM Win32_PnPEntity WHERE Present = TRUE AND Name LIKE '%Type Cover%'");
            using var results = s.Get();
            return results.Count > 0;
        }
        catch { return false; }
    }
}
