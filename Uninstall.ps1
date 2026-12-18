# Removes the shortcuts created by Install.ps1. If desktop mode is currently
# forced, first toggles back to "let Windows decide" (prompts for admin).

$ErrorActionPreference = 'Stop'

if (Get-ScheduledTask -TaskName ForceDesktopMode -ErrorAction SilentlyContinue) {
    Write-Host 'Desktop mode is forced; returning control to Windows...'
    & (Join-Path $PSScriptRoot 'src\Toggle-TabletMode.ps1')
}

$name = 'Toggle Tablet Mode.lnk'
foreach ($dir in [Environment]::GetFolderPath('Programs'), [Environment]::GetFolderPath('Desktop')) {
    $path = Join-Path $dir $name
    if (Test-Path $path) { Remove-Item $path; Write-Host "Removed $path" }
}
