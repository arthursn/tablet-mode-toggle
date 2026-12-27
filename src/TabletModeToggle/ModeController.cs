using System;
using System.Threading;

namespace TabletModeToggle;

internal sealed class ModeController
{
    private readonly Settings _settings;
    private SlateWatcher? _watcher;

    public Mode Current { get; private set; } = Mode.Auto;
    public event Action? ModeChanged;

    public ModeController(Settings settings) => _settings = settings;

    /// <summary>Applies a mode. Throws on failure, leaving the previous mode in place.</summary>
    public void SetMode(Mode target)
    {
        StopWatcher();
        try
        {
            if (target == Mode.Desktop)
            {
                SlateMode.Set(1);
                _watcher = new SlateWatcher(1);
                _watcher.Start();
            }
            else
            {
                int value = SlateMode.IsTypeCoverPresent() ? 1 : 0;
                SlateMode.Set(value);
                Thread.Sleep(1500);
                if (SlateMode.Get() != value) SlateMode.Set(value);   // one retry if something raced us
            }
        }
        catch
        {
            // Restore the watcher for the mode we were in.
            if (Current == Mode.Desktop) { _watcher = new SlateWatcher(1); _watcher.Start(); }
            throw;
        }
        Current = target;
        _settings.Mode = target;
        _settings.Save();
        ModeChanged?.Invoke();
    }

    public void Toggle() => SetMode(Current == Mode.Desktop ? Mode.Auto : Mode.Desktop);

    public void StopWatcher()
    {
        _watcher?.Stop();
        _watcher = null;
    }
}
