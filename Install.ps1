# Creates "Tablet Mode" shortcuts (Start Menu, and Desktop unless -NoDesktop)
# pointing at src\TabletModeGui.ps1 in this repo. Does not need admin; the app
# asks for elevation when opened. Re-run after moving the repo.

param([switch]$NoDesktop)

$ErrorActionPreference = 'Stop'

$gui     = Join-Path $PSScriptRoot 'src\TabletModeGui.ps1'
$psExe   = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
$name    = 'Tablet Mode.lnk'
$oldName = 'Toggle Tablet Mode.lnk'   # from the earlier two-way toggle

$targets = @([Environment]::GetFolderPath('Programs'))
if (-not $NoDesktop) { $targets += [Environment]::GetFolderPath('Desktop') }

$shell = New-Object -ComObject WScript.Shell
foreach ($dir in $targets) {
    $lnk = $shell.CreateShortcut((Join-Path $dir $name))
    $lnk.TargetPath       = $psExe
    $lnk.Arguments        = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$gui`""
    $lnk.WorkingDirectory = Split-Path $gui
    $lnk.IconLocation     = "$env:WINDIR\System32\shell32.dll,173"
    $lnk.Description      = 'Choose tablet, desktop, or automatic mode'
    $lnk.Save()
    Write-Host "Created $(Join-Path $dir $name)"
}

foreach ($dir in [Environment]::GetFolderPath('Programs'), [Environment]::GetFolderPath('Desktop')) {
    $old = Join-Path $dir $oldName
    if (Test-Path $old) { Remove-Item $old; Write-Host "Removed old shortcut $old" }
}

# The watcher path is baked into the scheduled task when a mode is forced.
# If the repo moved (or the task predates the GUI), it points at a stale path.
$watcher = Join-Path $PSScriptRoot 'src\Watch-SlateMode.ps1'
$task    = Get-ScheduledTask -TaskName ForceSlateMode -ErrorAction SilentlyContinue
$legacy  = Get-ScheduledTask -TaskName ForceDesktopMode -ErrorAction SilentlyContinue
if ($legacy -or ($task -and $task.Actions[0].Arguments -notlike "*$watcher*")) {
    Write-Warning ('A forced mode is set by a task pointing at an old location. ' +
                   'Open the Tablet Mode app once and it will update the task.')
}
