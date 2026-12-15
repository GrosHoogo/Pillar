using System.Globalization;
using System.Windows;
using System.Windows.Data;

namespace Pillar.App.Views;

/// <summary>true collapses, false shows.</summary>
public sealed class InverseBoolToVisibility : IValueConverter
{
    public object Convert(object value, Type targetType, object parameter, CultureInfo culture) =>
        value is true ? Visibility.Collapsed : Visibility.Visible;
    public object ConvertBack(object value, Type targetType, object parameter, CultureInfo culture) => throw new NotSupportedException();
}

/// <summary>Null collapses, anything else shows.</summary>
public sealed class NotNullToVisibility : IValueConverter
{
    public object Convert(object value, Type targetType, object parameter, CultureInfo culture) =>
        value is null ? Visibility.Collapsed : Visibility.Visible;
    public object ConvertBack(object value, Type targetType, object parameter, CultureInfo culture) => throw new NotSupportedException();
}

/// <summary>Percent (0..100) to a stroke dash pattern that draws that share of a ring (diameter 32, stroke 4).</summary>
public sealed class RingDashConverter : IValueConverter
{
    private const double Circumference = Math.PI * 28 / 4;   // in stroke-width units
    public object Convert(object value, Type targetType, object parameter, CultureInfo culture)
    {
        var fraction = System.Math.Clamp(System.Convert.ToDouble(value, CultureInfo.InvariantCulture) / 100, 0, 1);
        return new System.Windows.Media.DoubleCollection { fraction * Circumference, Circumference + 2 };
    }
    public object ConvertBack(object value, Type targetType, object parameter, CultureInfo culture) => throw new NotSupportedException();
}

/// <summary>"normal" / "orange" / "red" to a progress color.</summary>
public sealed class LevelBrushConverter : IValueConverter
{
    private static readonly System.Windows.Media.Brush Orange = Frozen("#FF9F0A"), Red = Frozen("#FF453A"), Normal = Frozen("#FFFFFF");
    private static System.Windows.Media.Brush Frozen(string hex)
    {
        var b = new System.Windows.Media.SolidColorBrush((System.Windows.Media.Color)System.Windows.Media.ColorConverter.ConvertFromString(hex));
        b.Freeze();
        return b;
    }
    public object Convert(object value, Type targetType, object parameter, CultureInfo culture) =>
        (value as string) switch { "red" => Red, "orange" => Orange, _ => Normal };
    public object ConvertBack(object value, Type targetType, object parameter, CultureInfo culture) => throw new NotSupportedException();
}

/// <summary>Active step dot is fully opaque, the others are dim.</summary>
public sealed class DotOpacityConverter : IValueConverter
{
    public object Convert(object value, Type targetType, object parameter, CultureInfo culture) => value is true ? 1.0 : 0.28;
    public object ConvertBack(object value, Type targetType, object parameter, CultureInfo culture) => throw new NotSupportedException();
}
