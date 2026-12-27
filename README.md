# tablet-mode-toggle

Manual tablet/desktop mode switch for Windows 11 convertibles (built for a Surface Pro 8).

Windows 11 picks its tablet or desktop posture from a single registry value,
`HKLM\SYSTEM\CurrentControlSet\Control\PriorityControl\ConvertibleSlateMode`
(`0` = tablet, `1` = desktop/laptop). On a Surface only the Type Cover flips it, so a
Bluetooth keyboard leaves the device stuck in tablet mode. There is no built-in toggle.

## Modes

**Tablet Mode** is a tray app. It stays in the notification area (the `^` overflow, if
Windows hides it) and has a touch-friendly window with two large buttons. The current
mode is highlighted:

| Mode | What happens |
|---|---|
| **Force desktop** | Sets the value to `1` and holds it there. The app watches the key and puts `1` back whenever Windows changes it, e.g. after sleep. |
| **Let Windows decide** | Stops watching, then sets the value to `1` if a Type Cover is present, otherwise `0`. Windows manages it from then on. |

Every change broadcasts `WM_SETTINGCHANGE "ConvertibleSlateMode"` so Explorer updates
right away.

There is no "force tablet" option. Holding the value at `0` does not override Windows 11's
own posture rules while a keyboard is attached, so it had no useful effect.

## Tray icon and shortcut

- The icon shows the current mode. Left-click opens the window; right-click offers
  **Force desktop**, **Let Windows decide**, **Settings...** and **Exit**.
- Closing the window keeps the app running in the tray. **Exit** quits it. While the app
  is not running, a forced desktop mode is not held.
- A global shortcut (default **Ctrl+Win+T**) toggles between the two modes from anywhere.
  Press **Change** in the window, then the new combination. It needs at least one of
  Ctrl, Alt, Shift or Win, and is rejected if another app already uses it.
- Settings live in `%APPDATA%\TabletModeToggle\settings.json`. The forced mode is restored
  when the app starts.

## Install

Requires the [.NET 8 SDK](https://dotnet.microsoft.com/download/dotnet/8.0) to build and
the .NET 8 Desktop Runtime to run.

```powershell
powershell -ExecutionPolicy Bypass -File .\Install.ps1            # Start Menu + Desktop
powershell -ExecutionPolicy Bypass -File .\Install.ps1 -NoDesktop # Start Menu only
```

This publishes the app to `%LOCALAPPDATA%\Programs\TabletModeToggle` and creates **Tablet
Mode** shortcuts. Re-run it to update (exit the app first). Opening the app shows one UAC
prompt, because the key is under HKLM.

**Starting with Windows:** Windows does not auto-start apps that require admin from the
Startup folder, so open **Tablet Mode** from the Start Menu once per session. (An elevated
logon task would remove that step.)

If you used the PowerShell version, the app removes its `ForceSlateMode` task and watcher
the first time it starts and carries the forced mode over.

## Uninstall

```powershell
powershell -ExecutionPolicy Bypass -File .\Uninstall.ps1                  # keep settings
powershell -ExecutionPolicy Bypass -File .\Uninstall.ps1 -RemoveSettings
```

This quits the app, returns control to Windows (one UAC prompt), then removes the
shortcuts and installed files.

## Files

- `src/TabletModeToggle/`: the .NET 8 WPF tray app (`app.manifest` requires admin).
  `--mode Auto|Desktop --exit` applies a mode and quits, without a window.
- `Install.ps1` / `Uninstall.ps1`: publish/remove the app and its shortcuts

## Troubleshooting

- **Taskbar doesn't change:** check the value with
  `Get-ItemProperty HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl`. If it
  changed and Explorer didn't react, restart Explorer or sign out and back in.
- **Shortcut doesn't work:** another app or Windows owns that combination. Pick another in
  the window.

## License

[MIT](LICENSE)
