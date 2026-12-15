namespace Pillar.Core.Battery;

public readonly record struct BatterySnapshot(int Percent, bool IsOnACPower, bool IsCharging, bool IsFullyCharged)
{
    public int Percent { get; } = Math.Clamp(Percent, 0, 100);
}

public enum BatteryEventKind { PluggedIn, Unplugged, Low, Critical, FullyCharged, Recovered }
public readonly record struct BatteryEvent(BatteryEventKind Kind, int Percent = 0);

/// <summary>Turns a stream of battery snapshots into discrete events. The first snapshot only sets the baseline.</summary>
public sealed class BatteryEventDetector
{
    private BatterySnapshot? _previous;
    private bool _lowFired, _criticalFired;

    public BatteryEventDetector(int lowThreshold = 20, int criticalThreshold = 10) { LowThreshold = lowThreshold; CriticalThreshold = criticalThreshold; }
    public int LowThreshold { get; }
    public int CriticalThreshold { get; }

    public IReadOnlyList<BatteryEvent> Ingest(BatterySnapshot s)
    {
        var events = new List<BatteryEvent>();
        if (_previous is { } p)
        {
            if (!p.IsOnACPower && s.IsOnACPower) events.Add(new(BatteryEventKind.PluggedIn));
            if (p.IsOnACPower && !s.IsOnACPower) events.Add(new(BatteryEventKind.Unplugged));
            if (s.IsOnACPower && s.IsFullyCharged && !p.IsFullyCharged) events.Add(new(BatteryEventKind.FullyCharged));
        }
        if (s.IsOnACPower || s.Percent > LowThreshold)
        {
            if (_lowFired || _criticalFired) events.Add(new(BatteryEventKind.Recovered));
            _lowFired = _criticalFired = false;
        }
        else if (s.Percent <= CriticalThreshold && !_criticalFired)
        {
            _criticalFired = _lowFired = true;
            events.Add(new(BatteryEventKind.Critical, s.Percent));
        }
        else if (s.Percent <= LowThreshold && !_lowFired)
        {
            _lowFired = true;
            events.Add(new(BatteryEventKind.Low, s.Percent));
        }
        _previous = s;
        return events;
    }
}
