# Quits the tray app, returns control to Windows if a mode is forced (prompts for
# admin), then removes the shortcuts and installed files.
# Pass -RemoveSettings to also delete %APPDATA%\TabletModeToggle.

param([switch]$RemoveSettings)

$ErrorActionPreference = 'Stop'

$dest = Join-Path $env:LOCALAPPDATA 'Programs\TabletModeToggle'
$exe  = Join-Path $dest 'TabletModeToggle.exe'

$legacyTask = Get-ScheduledTask -TaskName ForceSlateMode, ForceDesktopMode -ErrorAction SilentlyContinue
if ((Test-Path $exe) -or $legacyTask) {
    Write-Host 'Returning control to Windows (admin prompt)...'
    # The app runs elevated, so stopping it and handing the mode back needs elevation too.
    $cmd = "Get-Process TabletModeToggle -ErrorAction SilentlyContinue | Stop-Process -Force; " +
           "Start-Sleep -Milliseconds 500; " +
           "if (Test-Path '$exe') { `$p = Start-Process '$exe' -ArgumentList '--mode','auto','--exit' -Wait -PassThru; exit `$p.ExitCode }"
    $p = Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -Wait -PassThru `
            -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', $cmd
    if ($p.ExitCode) { throw 'Could not return control to Windows; nothing was removed.' }
}

foreach ($dir in [Environment]::GetFolderPath('Programs'), [Environment]::GetFolderPath('Desktop')) {
    foreach ($name in 'Tablet Mode.lnk', 'Toggle Tablet Mode.lnk') {
        $path = Join-Path $dir $name
        if (Test-Path $path) { Remove-Item $path; Write-Host "Removed $path" }
    }
}
if (Test-Path $dest) { Remove-Item $dest -Recurse -Force; Write-Host "Removed $dest" }
if ($RemoveSettings) {
    $s = Join-Path $env:APPDATA 'TabletModeToggle'
    if (Test-Path $s) { Remove-Item $s -Recurse -Force; Write-Host "Removed $s" }
}
