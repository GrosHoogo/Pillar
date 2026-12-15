using System.Windows.Forms;
using System.Windows.Threading;
using Microsoft.Win32;
using Pillar.Core.Battery;

namespace Pillar.App.Services;

/// <summary>Raises battery events from power-status changes. A 60 s check runs only while the PC is on battery.</summary>
public sealed class BatteryService : IDisposable
{
    private readonly BatteryEventDetector _detector = new();
    private readonly DispatcherTimer _timer = new() { Interval = TimeSpan.FromSeconds(60) };
    private bool _running;

    public event Action<BatteryEvent>? Event;
    /// <summary>False on desktops and other PCs without a battery.</summary>
    public bool HasBattery => (SystemInformation.PowerStatus.BatteryChargeStatus & BatteryChargeStatus.NoSystemBattery) == 0;

    public void Start()
    {
        if (_running || !HasBattery) return;
        _running = true;
        SystemEvents.PowerModeChanged += OnPowerMode;
        _timer.Tick += (_, _) => Sample();
        Sample();
    }

    public void Stop()
    {
        if (!_running) return;
        _running = false;
        SystemEvents.PowerModeChanged -= OnPowerMode;
        _timer.Stop();
    }

    private void OnPowerMode(object sender, PowerModeChangedEventArgs e) =>
        System.Windows.Application.Current?.Dispatcher.BeginInvoke(new Action(Sample));

    private void Sample()
    {
        var p = SystemInformation.PowerStatus;
        var online = p.PowerLineStatus == PowerLineStatus.Online;
        var percent = (int)Math.Round(Math.Clamp(p.BatteryLifePercent, 0f, 1f) * 100);
        var charging = (p.BatteryChargeStatus & BatteryChargeStatus.Charging) != 0;
        foreach (var e in _detector.Ingest(new BatterySnapshot(percent, online, charging, online && !charging && percent >= 100)))
            Event?.Invoke(e);
        if (online) _timer.Stop(); else if (!_timer.IsEnabled) _timer.Start();
    }

    public void Dispose() => Stop();
}
