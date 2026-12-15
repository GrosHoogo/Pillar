using System.Windows;
using System.Windows.Media.Animation;
using System.Windows.Interop;
using Pillar.App.Native;
using Pillar.App.ViewModels;
using Pillar.Core.Island;
using Pillar.Core.Settings;

namespace Pillar.App.Views;

/// <summary>
/// The floating pill. A topmost tool window that never takes focus on its own (WS_EX_NOACTIVATE), so it cannot
/// interrupt typing or block the app underneath. It is pinned to the top-center of the primary monitor.
/// </summary>
public partial class IslandWindow : Window
{
    private readonly IslandViewModel _vm;
    private IntPtr _hwnd;
    private SwipeRecognizer _swipe = new(GestureThresholds.For(GestureSensitivity.Medium));
    private readonly System.Windows.Threading.DispatcherTimer _swipeIdle = new() { Interval = TimeSpan.FromMilliseconds(180) };
    private GestureSensitivity _swipeSensitivity = GestureSensitivity.Medium;

    public IslandWindow(IslandViewModel vm)
    {
        InitializeComponent();
        DataContext = _vm = vm;
        MouseEnter += (_, _) => _vm.HoverEnter();
        MouseLeave += (_, _) => _vm.HoverLeave();
        SizeChanged += (_, _) => UpdateCorners();
        PreviewMouseWheel += (_, e) => OnScroll(0, -e.Delta);
        _swipeIdle.Tick += (_, _) => { _swipeIdle.Stop(); _swipe.End(); };
        _vm.ModeChanged += mode => Dispatcher.BeginInvoke(() => Present(mode, animate: true));
        Deactivated += (_, _) => EndTextInput();
        Microsoft.Win32.SystemEvents.DisplaySettingsChanged += (_, _) => Dispatcher.BeginInvoke(() => Present(_vm.Mode, animate: false));
    }

    protected override void OnSourceInitialized(EventArgs e)
    {
        base.OnSourceInitialized(e);
        _hwnd = new WindowInteropHelper(this).Handle;
        Win32.MakeToolWindow(_hwnd, activatable: false);
        HwndSource.FromHwnd(_hwnd)?.AddHook(WndProc);
        Present(_vm.Mode, animate: false);
    }

    /// <summary>Horizontal two-finger scrolling arrives as WM_MOUSEHWHEEL, which WPF does not surface.</summary>
    private IntPtr WndProc(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
    {
        if (msg == Win32Extras.WM_MOUSEHWHEEL) OnScroll((short)((wParam.ToInt64() >> 16) & 0xFFFF), 0);
        return IntPtr.Zero;
    }

    /// <summary>
    /// Feeds scroll deltas to the swipe recognizer. Positive x means fingers moved right; positive y means down.
    /// Gestures never mark the event handled, so lists inside the island keep scrolling. "Reverse swipes" flips the result
    /// for touchpads set the other way.
    /// </summary>
    private void OnScroll(double dx, double dy)
    {
        var s = _vm.Settings;
        if (!s.SwipeBetweenTabs && !s.SwipeToOpen && !_vm.IsMediaMode) return;
        if (_swipeSensitivity != s.GestureSensitivity)
        {
            _swipeSensitivity = s.GestureSensitivity;
            _swipe = new SwipeRecognizer(GestureThresholds.For(_swipeSensitivity));
        }
        if (!_swipeIdle.IsEnabled) _swipe.Begin();
        _swipeIdle.Stop(); _swipeIdle.Start();
        if (_swipe.Add(dx, dy, Environment.TickCount64 / 1000.0) is { } direction) _vm.HandleSwipe(direction);
    }

    private void UpdateCorners()
    {
        var radius = Math.Min(ActualHeight / 2, 30);
        // Flat style sits flush with the top edge, so only the bottom corners are rounded.
        Shell.CornerRadius = _vm.IsFlat ? new CornerRadius(0, 0, radius, radius) : new CornerRadius(radius);
    }

    /// <summary>Called when the search box is clicked: allow focus for the duration of the typing.</summary>
    public void BeginTextInput()
    {
        Win32.MakeToolWindow(_hwnd, activatable: true);
        Activate();
    }

    private void EndTextInput() => Win32.MakeToolWindow(_hwnd, activatable: false);

    private void Present(IslandMode mode, bool animate)
    {
        var size = IslandGeometry.SizeFor(mode, _vm.Scale);
        var monitor = new Pillar.Core.Island.Rect(0, 0, SystemParameters.PrimaryScreenWidth, SystemParameters.PrimaryScreenHeight);
        var frame = IslandGeometry.Frame(size, monitor, _vm.HorizontalOffset, _vm.TopGap);
        Top = frame.Y;
        UpdateCorners();

        var reduceMotion = !SystemParameters.ClientAreaAnimation;
        if (!animate || reduceMotion)
        {
            BeginAnimation(WidthProperty, null); BeginAnimation(HeightProperty, null); BeginAnimation(LeftProperty, null);
            Width = frame.Width; Height = frame.Height; Left = frame.X;
            _vm.FinishTransition();
            return;
        }

        var opening = mode is IslandMode.Expanded or IslandMode.Media or IslandMode.Notification;
        var duration = TimeSpan.FromMilliseconds(opening ? 320 : 220);
        IEasingFunction ease = opening ? new BackEase { EasingMode = EasingMode.EaseOut, Amplitude = 0.25 }
                                       : new CubicEase { EasingMode = EasingMode.EaseInOut };
        DoubleAnimation Make(double to) => new(to, duration) { EasingFunction = ease };
        var width = Make(frame.Width);
        width.Completed += (_, _) => _vm.FinishTransition();
        BeginAnimation(WidthProperty, width);
        BeginAnimation(HeightProperty, Make(frame.Height));
        BeginAnimation(LeftProperty, Make(frame.X));

        if (mode == IslandMode.Expanded)
        {
            // Fade the dashboard in slightly after the shape starts growing.
            Layers.BeginAnimation(OpacityProperty, new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(220)) { BeginTime = TimeSpan.FromMilliseconds(90) });
        }
        else Layers.BeginAnimation(OpacityProperty, null);
    }
}
