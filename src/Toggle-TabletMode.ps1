# Toggles between two behaviours:
#   FORCE DESKTOP  - registers + starts the "ForceDesktopMode" task, which holds
#                    ConvertibleSlateMode = 1 (also re-applied at every logon).
#   LET WINDOWS DECIDE - removes the task and hands the value back to Windows
#                    (1 if a Surface Type Cover is present, otherwise 0).

param([string]$User = "$env:USERDOMAIN\$env:USERNAME")

$TaskName = 'ForceDesktopMode'
$Watcher  = Join-Path $PSScriptRoot 'Watch-DesktopMode.ps1'

# --- self-elevate (pass the original user so the task is created for them) ---
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
           ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass',
        '-File', "`"$PSCommandPath`"", '-User', "`"$User`"")
    return
}

Add-Type -Namespace SlateMode -Name Native -MemberDefinition @'
[DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam,
    string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
'@

function Set-SlateMode([int]$Value) {
    Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl' `
        -Name ConvertibleSlateMode -Value $Value -Type DWord
    $r = [UIntPtr]::Zero
    [void][SlateMode.Native]::SendMessageTimeout([IntPtr]0xffff, 0x1A, [UIntPtr]::Zero,
        'ConvertibleSlateMode', 2, 1000, [ref]$r)
}

function Show-Note([string]$Text) {
    (New-Object -ComObject WScript.Shell).Popup($Text, 3, 'Tablet mode', 0x40) | Out-Null
}

if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
    # ---------- currently forcing desktop -> let Windows decide ----------
    Stop-ScheduledTask       -TaskName $TaskName -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false

    # Stop-ScheduledTask returns before the watcher is gone (and may only kill its
    # conhost parent). Kill the watcher explicitly and wait, or it will see our
    # write below and flip the value straight back to 1.
    $procs = Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='conhost.exe'" |
             Where-Object CommandLine -like '*Watch-DesktopMode.ps1*'
    foreach ($p in $procs) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
    foreach ($p in $procs) { Wait-Process -Id $p.ProcessId -Timeout 5 -ErrorAction SilentlyContinue }

    $cover = Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
             Where-Object FriendlyName -like '*Type Cover*'
    $target = if ($cover) { 1 } else { 0 }

    Set-SlateMode $target
    Start-Sleep -Milliseconds 1500
    $now = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl').ConvertibleSlateMode
    if ($now -ne $target) { Set-SlateMode $target }   # one retry if something raced us

    Show-Note ("Let Windows decide (automatic). Posture: " + $(if ($target) { 'desktop' } else { 'tablet' }))
}
else {
    # ---------- currently automatic -> force desktop ----------
    $action = New-ScheduledTaskAction -Execute 'conhost.exe' -Argument (
        "--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$Watcher`"")
    $trigger   = New-ScheduledTaskTrigger -AtLogOn -User $User
    $principal = New-ScheduledTaskPrincipal -UserId $User -LogonType Interactive -RunLevel Highest
    $settings  = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) `
                    -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew

    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger `
        -Principal $principal -Settings $settings `
        -Description 'Holds ConvertibleSlateMode=1 (desktop posture). Remove with Toggle-TabletMode.ps1.' | Out-Null
    Start-ScheduledTask -TaskName $TaskName

    Set-SlateMode 1
    Show-Note 'Desktop mode forced.'
}
