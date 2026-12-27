# Builds the Tablet Mode tray app, installs it to %LOCALAPPDATA%\Programs\TabletModeToggle
# and creates "Tablet Mode" shortcuts (Start Menu, and Desktop unless -NoDesktop).
# Needs the .NET 8 SDK to build and the .NET 8 Desktop Runtime to run. Does not need
# admin; the app asks for elevation when opened. Re-run to update.

param([switch]$NoDesktop)

$ErrorActionPreference = 'Stop'

$project = Join-Path $PSScriptRoot 'src\TabletModeToggle'
$dest    = Join-Path $env:LOCALAPPDATA 'Programs\TabletModeToggle'
$exe     = Join-Path $dest 'TabletModeToggle.exe'
$name    = 'Tablet Mode.lnk'

# The running app is elevated, so a normal shell can't stop it; ask the user to close it.
if (Get-Process TabletModeToggle -ErrorAction SilentlyContinue) {
    throw 'Tablet Mode is running. Right-click its tray icon, choose Exit, then re-run this script.'
}

dotnet publish $project -c Release -o $dest --nologo -v quiet
if ($LASTEXITCODE) { throw 'dotnet publish failed.' }

$targets = @([Environment]::GetFolderPath('Programs'))
if (-not $NoDesktop) { $targets += [Environment]::GetFolderPath('Desktop') }

$shell = New-Object -ComObject WScript.Shell
foreach ($dir in $targets) {
    $lnk = $shell.CreateShortcut((Join-Path $dir $name))
    $lnk.TargetPath       = $exe
    $lnk.WorkingDirectory = $dest
    $lnk.IconLocation     = "$env:WINDIR\System32\shell32.dll,173"
    $lnk.Description      = 'Switch between forced desktop mode and automatic mode'
    $lnk.Save()
    Write-Host "Created $(Join-Path $dir $name)"
}

# Shortcuts from the PowerShell versions pointed at powershell.exe; the new ones replace them.
foreach ($dir in [Environment]::GetFolderPath('Programs'), [Environment]::GetFolderPath('Desktop')) {
    $old = Join-Path $dir 'Toggle Tablet Mode.lnk'
    if (Test-Path $old) { Remove-Item $old; Write-Host "Removed old shortcut $old" }
}
if ($NoDesktop) {
    $old = Join-Path ([Environment]::GetFolderPath('Desktop')) $name
    if (Test-Path $old) { Remove-Item $old; Write-Host "Removed $old" }
}

Write-Host 'Installed. Open "Tablet Mode" from the Start Menu (one UAC prompt).'
