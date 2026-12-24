# tablet-mode-toggle

Manual tablet/desktop mode switch for Windows 11 convertibles (built for a Surface Pro 8).

Windows 11 picks its tablet or desktop posture from a single registry value,
`HKLM\SYSTEM\CurrentControlSet\Control\PriorityControl\ConvertibleSlateMode`
(`0` = tablet, `1` = desktop/laptop). On a Surface only the Type Cover flips it, so a
Bluetooth keyboard leaves the device stuck in tablet mode. There is no built-in toggle.

## Modes

The **Tablet Mode** app is a small, touch-friendly window with two large buttons. The
current mode is highlighted:

| Mode | What happens |
|---|---|
| **Force desktop** | Sets the value to `1` and registers a `ForceSlateMode` scheduled task (runs elevated at logon, hidden). The task watches the key and puts `1` back whenever Windows changes it, e.g. after sleep. |
| **Let Windows decide** | Removes the task and stops the watcher, then sets the value to `1` if a Type Cover is present, otherwise `0`. Windows manages it from then on. |

Every change broadcasts `WM_SETTINGCHANGE "ConvertibleSlateMode"` so Explorer updates
right away. The bottom of the window shows the current posture and the result of the
last change.

There is no "force tablet" option. Holding the value at `0` does not override Windows 11's
own posture rules while a keyboard is attached, so it had no useful effect.

## Install

```powershell
powershell -ExecutionPolicy Bypass -File .\Install.ps1            # Start Menu + Desktop
powershell -ExecutionPolicy Bypass -File .\Install.ps1 -NoDesktop # Start Menu only
```

This creates **Tablet Mode** shortcuts that point into this repo, and removes the old
**Toggle Tablet Mode** ones. Keep the repo where it is, or re-run `Install.ps1` after
moving it. Opening the app afterwards updates the scheduled task to the new location.
Right-click the Start Menu entry to pin it to Start or the taskbar. Opening the app
shows one UAC prompt, because the key is under HKLM. After that you can switch freely.

## Uninstall

```powershell
powershell -ExecutionPolicy Bypass -File .\Uninstall.ps1
```

If a mode is forced, this returns control to Windows first, then removes the shortcuts.

## Files

- `src/TabletModeGui.ps1`: the app (asks for elevation itself). With
  `-Mode Auto|Desktop`, it applies that mode without showing the window.
- `src/Watch-SlateMode.ps1`: the watcher run by the scheduled task (`-Value 0|1`)
- `Install.ps1` / `Uninstall.ps1`: create and remove the shortcuts

## Troubleshooting

- **Taskbar doesn't change:** check the value with
  `Get-ItemProperty HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl`. If it
  changed and Explorer didn't react, restart Explorer or sign out and back in.
- **Watcher status:** look for the `ForceSlateMode` task in Task Scheduler. (Older
  versions used `ForceDesktopMode`; the app replaces it the first time it opens.)

## License

[MIT](LICENSE)
