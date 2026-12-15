using System.Drawing;
using System.Threading;
using System.Windows;
using Pillar.App.ViewModels;
using Pillar.App.Views;
using Forms = System.Windows.Forms;

namespace Pillar.App;

public partial class App : System.Windows.Application
{
    private Mutex? _singleInstance;
    private IslandViewModel? _vm;
    private IslandWindow? _window;
    private Forms.NotifyIcon? _tray;
    private PaletteWindow? _palette;
    private Pillar.App.Services.HotKeyService? _hotKey;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        _singleInstance = new Mutex(true, @"Local\app.pillar.Pillar", out var isFirst);
        if (!isFirst) { Shutdown(); return; }

        Resources["Loc"] = Pillar.App.Services.Loc.Instance;   // XAML binds labels to this singleton
        _vm = new IslandViewModel();
        _window = new IslandWindow(_vm);
        _window.Show();
        BuildTray();
        _vm.PaletteRequested += ShowPalette;
        _hotKey = new Pillar.App.Services.HotKeyService();
        _hotKey.Pressed += () => Dispatcher.BeginInvoke(ShowPalette);
        _hotKey.Start();
        _ = _vm.StartAsync();
    }

    private void BuildTray()
    {
        var iconUri = new Uri("pack://application:,,,/Assets/Pillar.ico");
        using var stream = GetResourceStream(iconUri)!.Stream;
        _tray = new Forms.NotifyIcon
        {
            Icon = new Icon(stream),
            Text = Pillar.App.Services.Loc.T("tagline"),
            Visible = true,
        };
        _tray.DoubleClick += (_, _) => OpenTab(IslandTab.Home);
        RebuildTrayMenu();
        // Labels follow the language setting.
        Pillar.App.Services.Loc.Instance.PropertyChanged += (_, _) => Dispatcher.BeginInvoke(RebuildTrayMenu);
    }

    private void RebuildTrayMenu()
    {
        if (_tray is null) return;
        var menu = new Forms.ContextMenuStrip();
        menu.Items.Add(Pillar.App.Services.Loc.T("trayOpen"), null, (_, _) => OpenTab(IslandTab.Home));
        menu.Items.Add(Pillar.App.Services.Loc.T("palette") + "  (Ctrl+Alt+K)", null, (_, _) => ShowPalette());
        menu.Items.Add(Pillar.App.Services.Loc.T("tabSettings"), null, (_, _) => OpenTab(IslandTab.Settings));
        menu.Items.Add(Pillar.App.Services.Loc.T("cmdWelcome"), null, (_, _) => { OpenTab(IslandTab.Home); _vm?.StartOnboarding(); });
        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add(Pillar.App.Services.Loc.T("cmdQuit"), null, (_, _) => Shutdown());
        var old = _tray.ContextMenuStrip;
        _tray.ContextMenuStrip = menu;
        old?.Dispose();
        _tray.Text = Pillar.App.Services.Loc.T("tagline");
    }

    private void ShowPalette()
    {
        if (_vm is null) return;
        _palette ??= new PaletteWindow(_vm);
        _palette.ShowPalette();
    }

    private void OpenTab(IslandTab tab)
    {
        if (_vm is null) return;
        _vm.Tab = tab;
        _vm.OpenDashboard();
        _vm.Send(Pillar.Core.Island.IslandEvent.Hover(false));
    }

    protected override void OnExit(ExitEventArgs e)
    {
        if (_tray is not null) { _tray.Visible = false; _tray.Dispose(); }
        _hotKey?.Dispose();
        _vm?.Dispose();
        _singleInstance?.ReleaseMutex();
        _singleInstance?.Dispose();
        base.OnExit(e);
    }
}
