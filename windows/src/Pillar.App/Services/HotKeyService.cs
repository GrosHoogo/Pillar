using System.Windows.Interop;
using Pillar.App.Native;

namespace Pillar.App.Services;

/// <summary>Registers the global shortcut (Ctrl+Alt+K) through a hidden message-only window.</summary>
public sealed class HotKeyService : IDisposable
{
    private const int Id = 0x5049;
    private HwndSource? _source;

    public event Action? Pressed;
    public bool IsRegistered { get; private set; }

    public void Start()
    {
        if (_source is not null) return;
        _source = new HwndSource(new HwndSourceParameters("PillarHotKey") { ParentWindow = Win32.HWND_MESSAGE, Width = 0, Height = 0 });
        _source.AddHook(Hook);
        IsRegistered = Win32Extras.RegisterHotKey(_source.Handle, Id, Win32Extras.MOD_CONTROL | Win32Extras.MOD_ALT | Win32Extras.MOD_NOREPEAT, 0x4B);
    }

    private IntPtr Hook(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
    {
        if (msg == Win32Extras.WM_HOTKEY && wParam.ToInt32() == Id) { handled = true; Pressed?.Invoke(); }
        return IntPtr.Zero;
    }

    public void Dispose()
    {
        if (_source is null) return;
        if (IsRegistered) Win32Extras.UnregisterHotKey(_source.Handle, Id);
        _source.RemoveHook(Hook);
        _source.Dispose();
        _source = null;
    }
}
