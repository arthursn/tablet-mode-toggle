# tablet-mode-toggle

Manual tablet/desktop mode switch for Windows 11 convertibles (built for a Surface Pro 8).

Windows 11 picks its tablet or desktop posture from a single registry value,
`HKLM\SYSTEM\CurrentControlSet\Control\PriorityControl\ConvertibleSlateMode`
(`0` = tablet, `1` = desktop/laptop). On a Surface only the Type Cover flips it, so a
Bluetooth keyboard leaves the device stuck in tablet mode. There is no built-in toggle.

## Modes

The shortcut alternates between:

| Mode | What happens |
|---|---|
| **Force desktop** | Sets the value to `1` and registers a `ForceDesktopMode` scheduled task (runs elevated at logon, hidden). The task watches the key and puts `1` back whenever Windows changes it, e.g. after sleep. |
| **Let Windows decide** | Removes the task and stops the watcher, then sets the value to `1` if a Type Cover is present, otherwise `0`. Windows manages it from then on. |

Every change broadcasts `WM_SETTINGCHANGE "ConvertibleSlateMode"` so Explorer updates
right away. A short popup confirms the new mode.

## Install

```powershell
powershell -ExecutionPolicy Bypass -File .\Install.ps1            # Start Menu + Desktop
powershell -ExecutionPolicy Bypass -File .\Install.ps1 -NoDesktop # Start Menu only
```

This creates **Toggle Tablet Mode** shortcuts that point into this repo, so keep the
repo where it is, or re-run `Install.ps1` after moving it. Right-click the Start Menu
entry to pin it to Start or the taskbar. Each toggle shows a UAC prompt, because the key
is under HKLM.

## Uninstall

```powershell
powershell -ExecutionPolicy Bypass -File .\Uninstall.ps1
```

If desktop mode is forced, this returns control to Windows first, then removes the shortcuts.

## Files

- `src/Toggle-TabletMode.ps1`: the toggle (asks for elevation itself)
- `src/Watch-DesktopMode.ps1`: the watcher run by the scheduled task
- `Install.ps1` / `Uninstall.ps1`: create and remove the shortcuts

## Troubleshooting

- **Taskbar doesn't change:** check the value with
  `Get-ItemProperty HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl`. If it
  changed and Explorer didn't react, restart Explorer or sign out and back in.
- **Watcher status:** look for the `ForceDesktopMode` task in Task Scheduler.

## License

[MIT](LICENSE)
