# Keeps Windows in desktop (laptop) posture by holding ConvertibleSlateMode = 1.
# Runs elevated, in the user's session, from the "ForceDesktopMode" scheduled task.
# Windows rewrites the value on Type Cover events and sometimes after sleep; this
# watcher waits for any change to the key and immediately puts it back.

$ErrorActionPreference = 'Stop'

Add-Type -Namespace SlateMode -Name Native -MemberDefinition @'
[DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam,
    string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);

[DllImport("advapi32.dll", SetLastError = true)]
public static extern int RegNotifyChangeKeyValue(
    Microsoft.Win32.SafeHandles.SafeRegistryHandle hKey, bool bWatchSubtree,
    int dwNotifyFilter, Microsoft.Win32.SafeHandles.SafeWaitHandle hEvent, bool fAsynchronous);
'@

$keyPath   = 'SYSTEM\CurrentControlSet\Control\PriorityControl'
$valueName = 'ConvertibleSlateMode'

function Send-SlateBroadcast {
    $r = [UIntPtr]::Zero
    # HWND_BROADCAST, WM_SETTINGCHANGE, SMTO_ABORTIFHUNG
    [void][SlateMode.Native]::SendMessageTimeout([IntPtr]0xffff, 0x1A, [UIntPtr]::Zero,
        $valueName, 2, 1000, [ref]$r)
}

$key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($keyPath, $true)
$evt = New-Object System.Threading.AutoResetEvent $false

while ($true) {
    if ($key.GetValue($valueName) -ne 1) {
        $key.SetValue($valueName, 1, [Microsoft.Win32.RegistryValueKind]::DWord)
        Send-SlateBroadcast
    }
    # REG_NOTIFY_CHANGE_LAST_SET = 4; one-shot, so re-arm every loop.
    [void][SlateMode.Native]::RegNotifyChangeKeyValue($key.Handle, $false, 4, $evt.SafeWaitHandle, $true)
    # Wake on change, or every 30 s as a safety net.
    [void]$evt.WaitOne(30000)
}
