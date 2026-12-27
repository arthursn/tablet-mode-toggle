using System;
using System.Runtime.InteropServices;
using System.Threading;
using Microsoft.Win32;

namespace TabletModeToggle;

/// <summary>Puts ConvertibleSlateMode back to 1 whenever Windows changes it.</summary>
internal sealed class SlateWatcher
{
    [DllImport("advapi32.dll", SetLastError = true)]
    private static extern int RegNotifyChangeKeyValue(
        Microsoft.Win32.SafeHandles.SafeRegistryHandle hKey, bool watchSubtree,
        int filter, Microsoft.Win32.SafeHandles.SafeWaitHandle hEvent, bool async);

    private readonly int _value;
    private readonly ManualResetEvent _stop = new(false);
    private Thread? _thread;

    public SlateWatcher(int value) => _value = value;

    public void Start()
    {
        _thread = new Thread(Run) { IsBackground = true, Name = "SlateWatcher" };
        _thread.Start();
    }

    /// <summary>Stops the loop and waits for it, so it can't undo the caller's next write.</summary>
    public void Stop()
    {
        _stop.Set();
        _thread?.Join(5000);
        _stop.Dispose();
    }

    private void Run()
    {
        try
        {
            using var key = Registry.LocalMachine.OpenSubKey(SlateMode.KeyPath, true);
            if (key == null) return;
            using var changed = new AutoResetEvent(false);
            var handles = new WaitHandle[] { _stop, changed };
            while (true)
            {
                if (key.GetValue(SlateMode.ValueName) as int? != _value)
                {
                    key.SetValue(SlateMode.ValueName, _value, RegistryValueKind.DWord);
                    SlateMode.Broadcast();
                }
                // REG_NOTIFY_CHANGE_LAST_SET = 4; one-shot, re-armed each loop.
                RegNotifyChangeKeyValue(key.Handle, false, 4, changed.SafeWaitHandle, true);
                if (WaitHandle.WaitAny(handles, 30000) == 0) break;   // stop requested
            }
        }
        catch { /* key vanished or access lost; nothing sensible to do */ }
    }
}
