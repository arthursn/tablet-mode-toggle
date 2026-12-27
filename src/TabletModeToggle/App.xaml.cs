using System;
using System.Drawing;
using System.Drawing.Text;
using System.Runtime.InteropServices;
using System.Linq;
using System.Threading;
using System.Windows;
using Forms = System.Windows.Forms;

namespace TabletModeToggle;

public partial class App : Application
{
    [DllImport("user32.dll")] private static extern bool DestroyIcon(IntPtr handle);

    private Mutex? _mutex;
    private EventWaitHandle? _showEvent;
    private Forms.NotifyIcon? _tray;
    private Forms.ToolStripMenuItem? _itemDesktop, _itemAuto;
    private IntPtr _iconHandle;
    private MainWindow? _window;

    internal Settings Settings { get; private set; } = new();
    internal ModeController Controller { get; private set; } = null!;
    internal HotkeyManager Hotkeys { get; private set; } = null!;
    internal Hotkey? ActiveHotkey { get; set; }

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        ShutdownMode = ShutdownMode.OnExplicitShutdown;

        // Headless: "--mode auto --exit" returns control to Windows and quits (used by Uninstall.ps1).
        if (HandleHeadless(e.Args)) return;

        _mutex = new Mutex(true, @"Global\TabletModeToggle", out bool first);
        _showEvent = new EventWaitHandle(false, EventResetMode.AutoReset, @"Global\TabletModeToggle.Show");
        if (!first)
        {
            _showEvent.Set();
            Shutdown();
            return;
        }
        var listener = new Thread(() =>
        {
            while (_showEvent.WaitOne()) Dispatcher.BeginInvoke(new Action(ShowWindow));
        }) { IsBackground = true };
        listener.Start();

        Settings = Settings.Load();
        Controller = new ModeController(Settings);
        Hotkeys = new HotkeyManager();
        Hotkeys.Pressed += OnHotkey;

        bool migrated = LegacyMigration.Run();
        CreateTray();
        Controller.ModeChanged += UpdateTray;

        string? startupError = null;
        try
        {
            if (migrated || Settings.Mode == Mode.Desktop) Controller.SetMode(Mode.Desktop);
        }
        catch (Exception ex) { startupError = "Could not restore forced mode: " + ex.Message; }
        UpdateTray();

        var hk = Hotkey.Parse(Settings.Hotkey) ?? Hotkey.Parse("Ctrl+Win+T")!;
        if (Hotkeys.TryRegister(hk, out var err)) ActiveHotkey = hk;
        else startupError ??= $"Shortcut {hk} unavailable: {err}";

        ShowWindow(startupError);
    }

    private bool HandleHeadless(string[] args)
    {
        int i = Array.IndexOf(args, "--mode");
        if (i < 0 || i + 1 >= args.Length || !Array.Exists(args, a => a == "--exit")) return false;
        int code = 0;
        try
        {
            LegacyMigration.Run();
            var settings = Settings.Load();
            var target = args[i + 1].Equals("desktop", StringComparison.OrdinalIgnoreCase) ? Mode.Desktop : Mode.Auto;
            var c = new ModeController(settings);
            c.SetMode(target);
            c.StopWatcher();
        }
        catch { code = 1; }
        Shutdown(code);
        return true;
    }

    internal void ShowWindow() => ShowWindow(null);

    internal void ShowWindow(string? message)
    {
        _window ??= new MainWindow(this);
        _window.Show();
        if (_window.WindowState == WindowState.Minimized) _window.WindowState = WindowState.Normal;
        _window.Activate();
        if (message != null) _window.ShowMessage(message, true);
    }

    private void OnHotkey()
    {
        try
        {
            Controller.Toggle();
        }
        catch (Exception ex)
        {
            _tray?.ShowBalloonTip(3000, "Tablet Mode", "Could not switch: " + ex.Message, Forms.ToolTipIcon.Error);
        }
    }

    internal static string ModeText(Mode m) => m == Mode.Desktop ? "Desktop mode forced" : "Windows decides";

    private void CreateTray()
    {
        _itemDesktop = new Forms.ToolStripMenuItem("Force desktop", null, (_, _) => Apply(Mode.Desktop));
        _itemAuto = new Forms.ToolStripMenuItem("Let Windows decide", null, (_, _) => Apply(Mode.Auto));
        var menu = new Forms.ContextMenuStrip();
        menu.Items.Add(_itemDesktop);
        menu.Items.Add(_itemAuto);
        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add("Settings...", null, (_, _) => ShowWindow());
        menu.Items.Add("Exit", null, (_, _) => ExitApp());
        _tray = new Forms.NotifyIcon { ContextMenuStrip = menu, Visible = true };
        _tray.MouseClick += (_, ev) => { if (ev.Button == Forms.MouseButtons.Left) ShowWindow(); };
    }

    private void Apply(Mode m)
    {
        try { Controller.SetMode(m); }
        catch (Exception ex)
        {
            _tray?.ShowBalloonTip(3000, "Tablet Mode", "Could not switch: " + ex.Message, Forms.ToolTipIcon.Error);
        }
    }

    private void UpdateTray()
    {
        if (_tray == null) return;
        var m = Controller.Current;
        _tray.Text = "Tablet Mode: " + ModeText(m);
        _itemDesktop!.Checked = m == Mode.Desktop;
        _itemAuto!.Checked = m == Mode.Auto;

        var old = _iconHandle;
        using var bmp = new Bitmap(32, 32);
        using (var g = Graphics.FromImage(bmp))
        {
            g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
            var fontName = new InstalledFontCollection().Families.Any(f => f.Name == "Segoe Fluent Icons")
                ? "Segoe Fluent Icons" : "Segoe MDL2 Assets";
            using var font = new Font(fontName, 22, GraphicsUnit.Pixel);
            // E7F4 = desktop monitor, E895 = sync/auto
            g.DrawString(m == Mode.Desktop ? "\uE7F4" : "\uE895", font, Brushes.White, 2, 3);
        }
        _iconHandle = bmp.GetHicon();
        _tray.Icon = Icon.FromHandle(_iconHandle);
        if (old != IntPtr.Zero) DestroyIcon(old);
    }

    internal void ExitApp()
    {
        Controller.StopWatcher();
        Hotkeys.Dispose();
        if (_tray != null) { _tray.Visible = false; _tray.Dispose(); }
        _window?.AllowClose();
        Shutdown();
    }
}
