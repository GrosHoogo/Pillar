using Pillar.App.Native;

namespace Pillar.App.Services;

/// <summary>CPU and memory snapshots from public Win32 counters. Sampled only while the dashboard is visible.</summary>
public sealed class SystemStats
{
    private (long Idle, long Kernel, long User)? _previous;

    public int CpuPercent { get; private set; }
    public int MemoryPercent { get; private set; }
    public string MemoryText { get; private set; } = "";

    public void Sample()
    {
        if (Win32.CpuTimes() is { } now)
        {
            if (_previous is { } p)
            {
                var idle = now.Idle - p.Idle;
                var total = (now.Kernel - p.Kernel) + (now.User - p.User);   // kernel time already includes idle
                CpuPercent = total > 0 ? (int)Math.Clamp(Math.Round(100.0 * (total - idle) / total), 0, 100) : CpuPercent;
            }
            _previous = now;
        }
        if (Win32.Memory() is { } m)
        {
            MemoryPercent = m.Percent;
            MemoryText = $"{m.Used / 1_073_741_824.0:0.0} / {m.Total / 1_073_741_824.0:0.0} GB";
        }
    }
}
