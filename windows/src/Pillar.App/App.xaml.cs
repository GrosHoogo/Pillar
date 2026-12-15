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

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        _singleInstance = new Mutex(true, @"Local\app.pillar.Pillar", out var isFirst);
        if (!isFirst) { Shutdown(); return; }

        _vm = new IslandViewModel();
        _window = new IslandWindow(_vm);
        _window.Show();
        BuildTray();
        _ = _vm.StartAsync();
    }

    private void BuildTray()
    {
        var menu = new Forms.ContextMenuStrip();
        menu.Items.Add("Open Pillar", null, (_, _) => OpenTab(IslandTab.Home));
        menu.Items.Add("Settings", null, (_, _) => OpenTab(IslandTab.Settings));
        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add("Quit Pillar", null, (_, _) => Shutdown());
        var iconUri = new Uri("pack://application:,,,/Assets/Pillar.ico");
        using var stream = GetResourceStream(iconUri)!.Stream;
        _tray = new Forms.NotifyIcon
        {
            Icon = new Icon(stream),
            Text = "Pillar — Everything, in one little space.",
            ContextMenuStrip = menu,
            Visible = true,
        };
        _tray.DoubleClick += (_, _) => OpenTab(IslandTab.Home);
    }

    private void OpenTab(IslandTab tab)
    {
        if (_vm is null) return;
        _vm.Tab = tab;
        _vm.Send(Pillar.Core.Island.IslandEvent.ToggleExpanded);   // pinned open until the user moves away and back
        _vm.Send(Pillar.Core.Island.IslandEvent.Hover(false));
    }

    protected override void OnExit(ExitEventArgs e)
    {
        if (_tray is not null) { _tray.Visible = false; _tray.Dispose(); }
        _vm?.Dispose();
        _singleInstance?.ReleaseMutex();
        _singleInstance?.Dispose();
        base.OnExit(e);
    }
}
