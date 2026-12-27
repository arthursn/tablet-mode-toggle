using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Windows;
using System.Windows.Input;
using System.Windows.Media;

namespace TabletModeToggle;

public partial class MainWindow : Window
{
    private readonly App _app;
    private readonly Dictionary<string, System.Windows.Controls.RadioButton> _buttons;
    private bool _capturing;
    private bool _reallyClose;

    internal MainWindow(App app)
    {
        InitializeComponent();
        _app = app;
        _buttons = new() { ["Desktop"] = BtnDesktop, ["Auto"] = BtnAuto };
        app.Controller.ModeChanged += Refresh;
        Refresh();
        PreviewKeyDown += OnPreviewKeyDown;
    }

    private void Refresh()
    {
        foreach (var (k, b) in _buttons) b.IsChecked = k == _app.Controller.Current.ToString();
        if (!_capturing) HotkeyText.Text = _app.ActiveHotkey?.ToString() ?? "(none)";
    }

    internal void ShowMessage(string text, bool error = false)
    {
        MessageText.Text = text;
        MessageText.Foreground = error ? new SolidColorBrush(Color.FromRgb(0xC4, 0x2B, 0x1C))
                                       : new SolidColorBrush(Color.FromRgb(0x5C, 0x5C, 0x5C));
    }

    private void OnModeClick(object sender, RoutedEventArgs e)
    {
        var target = Enum.Parse<Mode>((string)((System.Windows.Controls.RadioButton)sender).Tag);
        if (target == _app.Controller.Current) { Refresh(); return; }
        foreach (var b in _buttons.Values) b.IsEnabled = false;
        ShowMessage("Switching...");
        Dispatcher.Invoke(System.Windows.Threading.DispatcherPriority.Background, () => { });
        try
        {
            _app.Controller.SetMode(target);
            ShowMessage(App.ModeText(target) + ".");
        }
        catch (Exception ex) { ShowMessage("Could not switch: " + ex.Message, true); Refresh(); }
        finally { foreach (var b in _buttons.Values) b.IsEnabled = true; }
    }

    private void OnQuitClick(object sender, RoutedEventArgs e) => _app.ExitApp();


    private void OnChangeClick(object sender, RoutedEventArgs e)
    {
        _capturing = !_capturing;
        BtnChange.Content = _capturing ? "Cancel" : "Change";
        HotkeyText.Text = _capturing ? "Press new shortcut..." : _app.ActiveHotkey?.ToString() ?? "(none)";
        if (_capturing) { ShowMessage("Hold Ctrl, Alt, Shift or Win and press a key. Esc cancels."); Focus(); }
    }

    private void OnPreviewKeyDown(object sender, KeyEventArgs e)
    {
        if (!_capturing) return;
        var key = e.Key == Key.System ? e.SystemKey : e.Key;
        e.Handled = true;
        if (key is Key.LeftCtrl or Key.RightCtrl or Key.LeftAlt or Key.RightAlt or Key.LeftShift
            or Key.RightShift or Key.LWin or Key.RWin or Key.None or Key.DeadCharProcessed) return;
        if (key == Key.Escape) { EndCapture(); ShowMessage(""); return; }

        var m = Mods.None;
        var km = Keyboard.Modifiers;
        if (km.HasFlag(ModifierKeys.Control)) m |= Mods.Ctrl;
        if (km.HasFlag(ModifierKeys.Alt)) m |= Mods.Alt;
        if (km.HasFlag(ModifierKeys.Shift)) m |= Mods.Shift;
        if (km.HasFlag(ModifierKeys.Windows) || Keyboard.IsKeyDown(Key.LWin) || Keyboard.IsKeyDown(Key.RWin)) m |= Mods.Win;
        if (m == Mods.None) { ShowMessage("Include at least one of Ctrl, Alt, Shift or Win.", true); return; }

        var next = new Hotkey(m, key);
        if (_app.Hotkeys.TryChange(_app.ActiveHotkey, next, out var err))
        {
            _app.ActiveHotkey = next;
            _app.Settings.Hotkey = next.ToString();
            _app.Settings.Save();
            EndCapture();
            ShowMessage($"Shortcut set to {next}.");
        }
        else
        {
            EndCapture();
            ShowMessage(err ?? "Could not register that shortcut.", true);
        }
    }

    private void EndCapture()
    {
        _capturing = false;
        BtnChange.Content = "Change";
        HotkeyText.Text = _app.ActiveHotkey?.ToString() ?? "(none)";
    }

    internal void AllowClose() => _reallyClose = true;

    protected override void OnClosing(CancelEventArgs e)
    {
        if (!_reallyClose) { e.Cancel = true; EndCapture(); Hide(); }
        base.OnClosing(e);
    }
}
