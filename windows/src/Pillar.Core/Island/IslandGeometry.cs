namespace Pillar.Core.Island;

public readonly record struct Size(double Width, double Height);
public readonly record struct Rect(double X, double Y, double Width, double Height)
{
    public double Right => X + Width;
    public double Bottom => Y + Height;
    public double MidX => X + Width / 2;
}

/// <summary>Pure layout math for the floating pill. All values are in device-independent pixels (DIPs).</summary>
public static class IslandGeometry
{
    /// <summary>Core size of the pill: the part the compact layouts grow from.</summary>
    public static readonly Size PillCore = new(140, 34);
    /// <summary>Idle footprint: a small visible capsule that doubles as the hover target.</summary>
    public static readonly Size PillIdle = new(110, 26);
    /// <summary>Gap between the top edge of the monitor and the pill.</summary>
    public const double TopGap = 8;

    public static Size SizeFor(IslandMode mode, double scale = 1)
    {
        var b = PillCore;
        var raw = mode switch
        {
            IslandMode.Idle => PillIdle,
            IslandMode.Compact => new Size(b.Width + 110, b.Height),
            IslandMode.MultiActivity => new Size(b.Width + 170, b.Height),
            IslandMode.Notification => new Size(Math.Max(b.Width + 180, 380), b.Height + 56),
            IslandMode.Media => new Size(Math.Max(b.Width + 190, 380), b.Height + 132),
            IslandMode.Expanded => new Size(Math.Max(b.Width + 640, 820), b.Height + 372),
            _ => PillIdle,
        };
        var s = Math.Clamp(scale, 0.7, 1.5);
        return new Size(raw.Width * s, raw.Height * s);
    }

    /// <summary>Frame pinned to the top-center of a monitor (screen coordinates, origin top-left).</summary>
    public static Rect Frame(Size size, Rect monitor, double horizontalOffset = 0, double topGap = TopGap) =>
        new(monitor.MidX - size.Width / 2 + horizontalOffset, monitor.Y + topGap, size.Width, size.Height);
}
