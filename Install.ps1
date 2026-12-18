# Creates "Toggle Tablet Mode" shortcuts (Start Menu, and Desktop unless -NoDesktop)
# pointing at src\Toggle-TabletMode.ps1 in this repo. Does not need admin; the
# toggle itself asks for elevation when clicked. Re-run after moving the repo.

param([switch]$NoDesktop)

$ErrorActionPreference = 'Stop'

$toggle = Join-Path $PSScriptRoot 'src\Toggle-TabletMode.ps1'
$psExe  = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
$name   = 'Toggle Tablet Mode.lnk'

$targets = @([Environment]::GetFolderPath('Programs'))
if (-not $NoDesktop) { $targets += [Environment]::GetFolderPath('Desktop') }

$shell = New-Object -ComObject WScript.Shell
foreach ($dir in $targets) {
    $lnk = $shell.CreateShortcut((Join-Path $dir $name))
    $lnk.TargetPath       = $psExe
    $lnk.Arguments        = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$toggle`""
    $lnk.WorkingDirectory = Split-Path $toggle
    $lnk.IconLocation     = "$env:WINDIR\System32\shell32.dll,173"
    $lnk.Description      = 'Toggle between forced desktop mode and letting Windows decide'
    $lnk.Save()
    Write-Host "Created $(Join-Path $dir $name)"
}

# The watcher path is baked into the scheduled task when desktop mode is forced.
# If the repo moved while forced, the task will point at a stale path.
$task = Get-ScheduledTask -TaskName ForceDesktopMode -ErrorAction SilentlyContinue
if ($task) {
    $watcher = Join-Path $PSScriptRoot 'src\Watch-DesktopMode.ps1'
    if ($task.Actions[0].Arguments -notlike "*$watcher*") {
        Write-Warning ('Desktop mode is currently forced by a task pointing at an old location. ' +
                       'Click the shortcut twice (off, then on) to re-register it.')
    }
}
