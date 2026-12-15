using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using Pillar.App.Native;
using Pillar.Core.Clipboard;

namespace Pillar.App.Services;

/// <summary>
/// Opt-in clipboard watcher. It listens for the system's clipboard-update message (no polling) and records
/// text and file lists only while enabled. Items flagged sensitive by Windows or by password managers are skipped.
/// </summary>
public sealed class ClipboardMonitor : IDisposable
{
    private readonly ClipboardStore _store;
    private readonly ClipboardPrivacyPolicy _policy = new();
    private HwndSource? _source;
    private bool _ignoreNext;

    public ClipboardMonitor(ClipboardStore store) => _store = store;
    public bool IsRunning => _source is not null;

    public void Start()
    {
        if (_source is not null) return;
        _source = new HwndSource(new HwndSourceParameters("PillarClipboard") { ParentWindow = Win32.HWND_MESSAGE, Width = 0, Height = 0 });
        _source.AddHook(WndProc);
        Win32.AddClipboardFormatListener(_source.Handle);
    }

    public void Stop()
    {
        if (_source is null) return;
        Win32.RemoveClipboardFormatListener(_source.Handle);
        _source.RemoveHook(WndProc);
        _source.Dispose();
        _source = null;
    }

    /// <summary>Puts an item back on the clipboard without recording it again.</summary>
    public void CopyBack(ClipboardItem item)
    {
        try
        {
            _ignoreNext = true;
            if (item.Kind == ClipboardKind.File && item.Text.Split('\n') is { Length: > 0 } paths)
            {
                var list = new System.Collections.Specialized.StringCollection();
                list.AddRange(paths);
                System.Windows.Clipboard.SetFileDropList(list);
            }
            else System.Windows.Clipboard.SetText(item.Text);
        }
        catch (COMException) { _ignoreNext = false; }
    }

    private IntPtr WndProc(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
    {
        if (msg == Win32.WM_CLIPBOARDUPDATE)
        {
            handled = true;
            if (_ignoreNext) { _ignoreNext = false; return IntPtr.Zero; }
            // Defer slightly: some apps are still writing when the message arrives.
            System.Windows.Application.Current.Dispatcher.BeginInvoke(new Action(Capture),
                System.Windows.Threading.DispatcherPriority.Background);
        }
        return IntPtr.Zero;
    }

    private void Capture()
    {
        for (var attempt = 0; attempt < 5; attempt++)
        {
            try
            {
                var data = System.Windows.Clipboard.GetDataObject();
                if (data is null) return;
                var formats = data.GetFormats();
                if (!_policy.ShouldRecord(Win32.ForegroundProcessName(), formats)) return;

                if (System.Windows.Clipboard.ContainsFileDropList())
                {
                    var files = System.Windows.Clipboard.GetFileDropList().Cast<string>().ToArray();
                    if (files.Length > 0)
                        _store.Add(new ClipboardItem { Kind = ClipboardKind.File, Text = string.Join('\n', files), SourceApp = Win32.ForegroundProcessName() });
                    return;
                }
                if (System.Windows.Clipboard.ContainsText())
                {
                    var text = System.Windows.Clipboard.GetText();
                    if (string.IsNullOrWhiteSpace(text) || text.Length > 100_000) return;
                    _store.Add(new ClipboardItem { Kind = ClipboardClassifier.KindOf(text), Text = text, SourceApp = Win32.ForegroundProcessName() });
                }
                return;
            }
            catch (COMException) { Thread.Sleep(30); }   // another app has the clipboard open: retry briefly
            catch (ExternalException) { Thread.Sleep(30); }
        }
    }

    public void Dispose() => Stop();
}
