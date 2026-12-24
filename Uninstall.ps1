# Removes the shortcuts created by Install.ps1. If a mode is currently forced,
# first returns control to Windows (prompts for admin).

$ErrorActionPreference = 'Stop'

if ((Get-ScheduledTask -TaskName ForceSlateMode   -ErrorAction SilentlyContinue) -or
    (Get-ScheduledTask -TaskName ForceDesktopMode -ErrorAction SilentlyContinue)) {
    Write-Host 'A mode is forced; returning control to Windows...'
    & (Join-Path $PSScriptRoot 'src\TabletModeGui.ps1') -Mode Auto
    if ($LASTEXITCODE) { throw 'Could not return control to Windows; shortcuts left in place.' }
}

foreach ($dir in [Environment]::GetFolderPath('Programs'), [Environment]::GetFolderPath('Desktop')) {
    foreach ($name in 'Tablet Mode.lnk', 'Toggle Tablet Mode.lnk') {
        $path = Join-Path $dir $name
        if (Test-Path $path) { Remove-Item $path; Write-Host "Removed $path" }
    }
}
