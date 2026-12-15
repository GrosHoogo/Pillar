using System.Collections.ObjectModel;
using System.Diagnostics;
using System.IO;
using Pillar.App.Services;
using Pillar.Core.Palette;

namespace Pillar.App.ViewModels;

public sealed record PaletteRow(PaletteResult Result, int Number)
{
    public string Title => Result.Title;
    public string? Subtitle => Result.Subtitle;
    public string Glyph => string.IsNullOrEmpty(Result.Glyph) ? "" : Result.Glyph;
    public string Hotkey => Number is >= 1 and <= 9 ? $"Ctrl+{Number}" : "";
}

/// <summary>
/// Backs the command palette: fuzzy commands, a calculator, web searches, apps from the Start menu, clipboard history and
/// the user's own commands (<c>%APPDATA%\Pillar\commands.json</c>, URLs and files only; nothing is ever run through a shell).
/// </summary>
public sealed class PaletteViewModel : ObservableObject
{
    private readonly IslandViewModel _vm;
    private readonly AppIndex _apps = new();
    private readonly PaletteEngine _engine = new();
    private readonly CommandsProvider _commands = new();
    private string _query = "";
    private int _selected;

    public event Action? CloseRequested;

    public PaletteViewModel(IslandViewModel vm)
    {
        _vm = vm;
        BuildCommands();
        _engine.Providers.Add(_commands);
        _engine.Providers.Add(new CalculatorProvider(text => System.Windows.Clipboard.SetText(text)));
        _engine.Providers.Add(new WebSearchProvider(OpenUri));
        _engine.Providers.Add(new FuncProvider(AppResults));
        _engine.Providers.Add(new FuncProvider(ClipboardResults));
        _engine.Providers.Add(new FuncProvider(CustomResults));
    }

    public ObservableCollection<PaletteRow> Rows { get; } = new();
    public string Query { get => _query; set { if (Set(ref _query, value)) Refresh(); } }
    public int Selected { get => _selected; set => Set(ref _selected, Math.Clamp(value, 0, Math.Max(Rows.Count - 1, 0))); }
    public bool HasRows => Rows.Count > 0;
    public bool IsEmpty => Rows.Count == 0 && _query.Trim().Length > 0;

    public void Reset() { _query = ""; Raise(nameof(Query)); Refresh(); }

    public void Move(int delta) => Selected += delta;

    public void RunSelected() => RunAt(Selected);

    public void RunAt(int index)
    {
        if (index < 0 || index >= Rows.Count) return;
        var row = Rows[index];
        CloseRequested?.Invoke();
        // The island or app may take focus; run after the palette has closed.
        System.Windows.Application.Current.Dispatcher.BeginInvoke(() => { try { row.Result.Run(); } catch (Exception e) when (e is System.ComponentModel.Win32Exception or IOException or InvalidOperationException) { } });
    }

    private void Refresh()
    {
        var results = _engine.Search(_query, limit: 20);
        // With an empty query show the fixed commands in their natural order.
        if (_query.Trim().Length == 0) results = _commands.Results("").OrderByDescending(r => r.Score).Take(9).ToList();
        Rows.Clear();
        var n = 1;
        foreach (var r in results) Rows.Add(new PaletteRow(r, n++));
        Selected = 0;
        Raise(nameof(HasRows)); Raise(nameof(IsEmpty));
    }

    private void BuildCommands()
    {
        void Add(string id, string title, string glyph, Action run, params string[] keywords) =>
            _commands.Commands.Add(new PaletteCommand(id, Loc.T(title), glyph, run, null, keywords));
        Add("go.home", "cmdHome", "", () => OpenTab(IslandTab.Home), "dashboard");
        Add("go.music", "cmdMusic", "", () => OpenTab(IslandTab.Music), "lyrics");
        Add("go.clipboard", "cmdClipboard", "", () => OpenTab(IslandTab.Clipboard), "history");
        Add("go.settings", "cmdSettings", "", () => OpenTab(IslandTab.Settings), "preferences", "options");
        Add("timer.5", "cmdTimer5", "", () => _vm.StartTimer.Execute("5"), "countdown");
        Add("timer.25", "cmdTimer25", "", () => _vm.StartTimer.Execute("25"), "pomodoro");
        Add("timer.focus", "cmdFocus", "", () => _vm.StartFocus.Execute(null), "pomodoro");
        Add("music.playpause", "cmdPlayPause", "", () => _vm.PlayPause.Execute(null), "pause", "resume");
        Add("music.next", "cmdNext", "", () => _vm.NextTrack.Execute(null), "skip");
        Add("music.previous", "cmdPrevious", "", () => _vm.PreviousTrack.Execute(null), "back");
        Add("tour", "cmdWelcome", "", () => _vm.StartOnboarding(), "onboarding", "intro");
        Add("quit", "cmdQuit", "", () => System.Windows.Application.Current.Shutdown(), "exit", "close");
    }

    private void OpenTab(IslandTab tab)
    {
        _vm.Tab = tab;
        _vm.OpenDashboard();
    }

    private IEnumerable<PaletteResult> AppResults(string query)
    {
        if (query.Length < 2) yield break;
        foreach (var app in _apps.Entries)
            if (FuzzyMatcher.Score(query, app.Name) is { } score)
            {
                var path = app.Path;
                yield return new PaletteResult("app." + app.Name, app.Name, Loc.T("application"), "", score, () => OpenPath(path));
            }
    }

    private IEnumerable<PaletteResult> ClipboardResults(string query)
    {
        if (query.Length < 2 || !_vm.ClipboardHistory) yield break;
        foreach (var item in _vm.Clipboard.Results(query).Take(5))
        {
            var captured = item;
            var title = item.Text.ReplaceLineEndings(" ");
            if (title.Length > 80) title = title[..80] + "…";
            yield return new PaletteResult("clip." + item.Id, title, Loc.T("copyAgain"), "", 40, () => _vm.CopyClipboardItem(captured));
        }
    }

    private IEnumerable<PaletteResult> CustomResults(string query)
    {
        foreach (var c in CustomCommands())
            if (new[] { c.Title }.Concat(c.Keywords ?? Array.Empty<string>()).Select(s => FuzzyMatcher.Score(query, s)).Where(s => s is not null).Select(s => s!.Value).DefaultIfEmpty(int.MinValue).Max() is var best && best != int.MinValue)
            {
                var uri = c.ResolvedUri!;
                yield return new PaletteResult("custom." + c.Title, c.Title, uri.IsFile ? uri.LocalPath : uri.Host, "", best + 3, () => OpenUri(uri));
            }
    }

    private IReadOnlyList<CustomCommand>? _custom;
    private IReadOnlyList<CustomCommand> CustomCommands()
    {
        if (_custom is not null) return _custom;
        var file = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Pillar", "commands.json");
        try { _custom = File.Exists(file) ? CustomCommand.Parse(File.ReadAllText(file)) : Array.Empty<CustomCommand>(); }
        catch (IOException) { _custom = Array.Empty<CustomCommand>(); }
        return _custom;
    }

    private static void OpenUri(Uri uri) => OpenPath(uri.IsFile ? uri.LocalPath : uri.AbsoluteUri);

    private static void OpenPath(string target) => Process.Start(new ProcessStartInfo(target) { UseShellExecute = true });

    private sealed class FuncProvider : IPaletteProvider
    {
        private readonly Func<string, IEnumerable<PaletteResult>> _f;
        public FuncProvider(Func<string, IEnumerable<PaletteResult>> f) => _f = f;
        public IEnumerable<PaletteResult> Results(string query) => _f(query);
    }
}
