namespace Pillar.Core.Island;

public enum SwipeDirection { Left, Right, Up, Down }
public enum GestureSensitivity { Low, Medium, High }

public static class GestureThresholds
{
    /// <summary>Travel, in device-independent pixels of scroll delta, before a swipe counts.</summary>
    public static double For(GestureSensitivity s) => s switch { GestureSensitivity.Low => 90, GestureSensitivity.High => 30, _ => 55 };
}

/// <summary>
/// Turns a stream of scroll deltas into at most one deliberate swipe per gesture. Deltas are in finger direction
/// (positive x = fingers moved right, positive y = moved down); the caller normalizes for the user's scroll setting.
/// </summary>
public sealed class SwipeRecognizer
{
    private double _dx, _dy, _lastFire = double.NegativeInfinity;
    private bool _fired;

    public SwipeRecognizer(double threshold, double cooldown = 0.4) { Threshold = threshold; Cooldown = cooldown; }

    public double Threshold { get; set; }
    public double Cooldown { get; }
    /// <summary>The dominant axis must be this many times larger than the other.</summary>
    public double Dominance { get; set; } = 1.6;

    public void Begin() { _dx = _dy = 0; _fired = false; }
    public void End() => Begin();

    public SwipeDirection? Add(double dx, double dy, double timeSeconds)
    {
        if (_fired) return null;
        _dx += dx; _dy += dy;
        if (timeSeconds - _lastFire < Cooldown) return null;
        double ax = Math.Abs(_dx), ay = Math.Abs(_dy);
        SwipeDirection? d = null;
        if (ax >= Threshold && ax >= ay * Dominance) d = _dx < 0 ? SwipeDirection.Left : SwipeDirection.Right;
        else if (ay >= Threshold && ay >= ax * Dominance) d = _dy < 0 ? SwipeDirection.Up : SwipeDirection.Down;
        if (d is not null) { _fired = true; _lastFire = timeSeconds; }
        return d;
    }
}
