using System;
using System.Diagnostics;
using System.Management;

namespace TabletModeToggle;

/// <summary>Removes the scheduled task and PowerShell watcher used by the old script version.</summary>
internal static class LegacyMigration
{
    /// <returns>True if a legacy forced-desktop task was found and removed.</returns>
    public static bool Run()
    {
        bool found = false;
        foreach (var name in new[] { "ForceSlateMode", "ForceDesktopMode" })
        {
            if (Schtasks("/Query /TN " + name) == 0)
            {
                found = true;
                Schtasks("/End /TN " + name);
                Schtasks("/Delete /F /TN " + name);
            }
        }
        try
        {
            using var s = new ManagementObjectSearcher(
                "SELECT ProcessId, CommandLine FROM Win32_Process WHERE Name='powershell.exe' OR Name='conhost.exe'");
            foreach (ManagementObject p in s.Get())
            {
                var cmd = p["CommandLine"] as string ?? "";
                if (cmd.Contains("Watch-SlateMode.ps1") || cmd.Contains("Watch-DesktopMode.ps1"))
                {
                    try { Process.GetProcessById(Convert.ToInt32(p["ProcessId"])).Kill(); found = true; }
                    catch { }
                }
            }
        }
        catch { }
        return found;
    }

    private static int Schtasks(string args)
    {
        try
        {
            using var p = Process.Start(new ProcessStartInfo("schtasks.exe", args)
            { CreateNoWindow = true, UseShellExecute = false, RedirectStandardOutput = true, RedirectStandardError = true });
            p!.WaitForExit(10000);
            return p.ExitCode;
        }
        catch { return -1; }
    }
}
