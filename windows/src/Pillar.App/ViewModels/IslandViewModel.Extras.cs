using System.Collections.ObjectModel;
using Pillar.App.Native;
using Pillar.App.Services;
using Pillar.Core.Battery;
using Pillar.Core.Downloads;
using Pillar.Core.Island;
using Pillar.Core.Localization;
using Pillar.Core.Settings;

namespace Pillar.App.ViewModels;

/// <summary>One switchable feature in Settings and in the welcome tour.</summary>
public sealed class ModuleRow : ObservableObject
{
    private readonly IslandViewModel _vm;
    public ModuleRow(string id, string glyph, string nameId, string hintId, IslandViewModel vm)
    {
        Id = id; Glyph = glyph; NameId = nameId; HintId = hintId; _vm = vm;
    }
    public string Id { get; }
    public string Glyph { get; }
    public string NameId { get; }
    public string HintId { get; }
    public string Name => Loc.T(NameId);
    public string Hint => Loc.T(HintId);
    public bool IsEnabled { get => _vm.IsModuleOn(Id); set { _vm.SetModule(Id, value); Raise(); } }
    public void Refresh() => Raise(nameof(IsEnabled));
    public System.Windows.Input.ICommand Toggle => new RelayCommand(() => IsEnabled = !IsEnabled);
}

public sealed partial class IslandViewModel
{
    // ------------------------------------------------------------------ modules
    private static readonly string[] TabOrder = { "Home", "Music", "Clipboard", "Settings" };

    public bool IsModuleOn(string id) => id switch
    {
        "clipboard" => _settings.ClipboardHistory,
        _ => !_settings.ModuleOverrides.TryGetValue(id, out var v) || v,
    };

    public void SetModule(string id, bool on)
    {
        if (id == "clipboard") { ApplySettings(s => s with { ClipboardHistory = on }); return; }
        ApplySettings(s => s with { ModuleOverrides = new Dictionary<string, bool>(s.ModuleOverrides) { [id] = on } });
    }

    public bool TimersOn => IsModuleOn("timers");
    public bool WeatherOn => _settings.WeatherEnabled;

    /// <summary>Starts or stops the background features according to the module switches.</summary>
    private void ApplyModules()
    {
        if (IsModuleOn("battery")) _battery.Start(); else _battery.Stop();
        if (IsModuleOn("downloads")) _downloads.Start(); else _downloads.Stop();
        var np = IsModuleOn("nowplaying");
        if (np != _nowPlayingOn)
        {
            _nowPlayingOn = np;
            if (np) _ = NowPlaying.StartAsync(); else OnTrack(null);
        }
        Raise(nameof(TimersOn));
        foreach (var m in Modules) m.Refresh();
    }

    private void OnBatteryEvent(BatteryEvent e)
    {
        switch (e.Kind)
        {
            case BatteryEventKind.PluggedIn: PostNotice(Loc.T("pluggedIn"), "", "", 3); break;
            case BatteryEventKind.Unplugged: PostNotice(Loc.T("onBattery"), "", "", 3); break;
            case BatteryEventKind.Low: PostNotice(Loc.T("batteryLow"), $"{e.Percent}%", "", 6); break;
            case BatteryEventKind.Critical: PostNotice(Loc.T("batteryCritical"), $"{e.Percent}%", "", 8); break;
            case BatteryEventKind.FullyCharged: PostNotice(Loc.T("batteryFull"), "100%", "", 4); break;
        }
    }

    private void OnDownloadEvent(DownloadEvent e)
    {
        var (title, glyph) = e.Kind switch
        {
            DownloadEventKind.Started => (Loc.T("downloadStarted"), ""),
            DownloadEventKind.Completed => (Loc.T("downloadDone"), ""),
            _ => (Loc.T("downloadCancelled"), ""),
        };
        PostNotice(title, e.Name, glyph, e.Kind == DownloadEventKind.Started ? 3 : 5);
    }

    // ------------------------------------------------------------------ dashboard data (loaded on demand, never in the background)
    private void OnDashboardShown()
    {
        if (!IsHomeTab) return;
        if (_settings.WeatherEnabled) _ = Weather.RefreshAsync();
        _ = Calendar.RefreshAsync();
        _ = Claude.ReloadIfStaleAsync();
        Calendar.Rebuild();
    }

    // ------------------------------------------------------------------ settings changes that need work
    private void OnSettingsChanged(PillarSettings old)
    {
        if (old.Language != _settings.Language)
        {
            Loc.Instance.Apply(_settings.Language);
            Weather.Relocalize(); Calendar.Rebuild(); Claude.Tick();
            foreach (var m in Modules) m.Refresh();
            Raise(nameof(LanguageLabel)); Raise(nameof(StyleLabel)); Raise(nameof(SensitivityLabel)); Raise(nameof(LyricsHint));
            OnTimersChanged();
        }
        if (old.Style != _settings.Style) { Raise(nameof(IsFlat)); Raise(nameof(StyleLabel)); Raise(nameof(TopGap)); }
        if (old.WeatherEnabled != _settings.WeatherEnabled)
        {
            if (_settings.WeatherEnabled) _ = Weather.RefreshAsync(force: true); else Weather.Disable();
            Raise(nameof(WeatherEnabled));
        }
        if (old.Fahrenheit != _settings.Fahrenheit && _settings.WeatherEnabled) _ = Weather.RefreshAsync(force: true);
        if (old.ClaudeLiveLimits != _settings.ClaudeLiveLimits)
        {
            if (_settings.ClaudeLiveLimits) _ = Claude.ReloadLimitsAsync(force: true); else Claude.Disconnect();
            Raise(nameof(ClaudeLiveLimits));
        }
        if (old.ModuleOverrides != _settings.ModuleOverrides || old.ClipboardHistory != _settings.ClipboardHistory) ApplyModules();
        foreach (var n in new[] { nameof(WeatherEnabled), nameof(Fahrenheit), nameof(ClaudeLiveLimits), nameof(SwipeBetweenTabs), nameof(SwipeToOpen),
                     nameof(ReverseSwipes), nameof(SensitivityLabel) })
            Raise(n);
    }

    public bool WeatherEnabled { get => _settings.WeatherEnabled; set => ApplySettings(s => s with { WeatherEnabled = value }); }
    public bool Fahrenheit { get => _settings.Fahrenheit; set => ApplySettings(s => s with { Fahrenheit = value }); }
    public bool ClaudeLiveLimits { get => _settings.ClaudeLiveLimits; set => ApplySettings(s => s with { ClaudeLiveLimits = value }); }
    public bool SwipeBetweenTabs { get => _settings.SwipeBetweenTabs; set => ApplySettings(s => s with { SwipeBetweenTabs = value }); }
    public bool SwipeToOpen { get => _settings.SwipeToOpen; set => ApplySettings(s => s with { SwipeToOpen = value }); }
    public bool ReverseSwipes { get => _settings.ReverseSwipes; set => ApplySettings(s => s with { ReverseSwipes = value }); }

    public string LanguageLabel => Loc.T(_settings.Language switch { AppLanguage.English => "languageEnglish", AppLanguage.French => "languageFrench", _ => "languageSystem" });
    public string StyleLabel => Loc.T(_settings.Style switch { IslandStyle.Flat => "shapeFlat", IslandStyle.Pill => "shapePill", _ => "shapeAuto" });
    public string SensitivityLabel => Loc.T(_settings.GestureSensitivity switch { GestureSensitivity.Low => "low", GestureSensitivity.High => "highS", _ => "medium" });

    public System.Windows.Input.ICommand CycleLanguage => new RelayCommand(() =>
        ApplySettings(s => s with { Language = (AppLanguage)(((int)s.Language + 1) % Enum.GetValues<AppLanguage>().Length) }));
    public System.Windows.Input.ICommand CycleStyle => new RelayCommand(() =>
        ApplySettings(s => s with { Style = (IslandStyle)(((int)s.Style + 1) % Enum.GetValues<IslandStyle>().Length) }));
    public System.Windows.Input.ICommand CycleSensitivity => new RelayCommand(() =>
        ApplySettings(s => s with { GestureSensitivity = (GestureSensitivity)(((int)s.GestureSensitivity + 1) % Enum.GetValues<GestureSensitivity>().Length) }));

    // ------------------------------------------------------------------ shape
    /// <summary>Flat: the island sits flush with the top edge of the screen (square top corners).</summary>
    public bool IsFlat => _settings.Style == IslandStyle.Flat;
    public double TopGap => IsFlat ? 0 : IslandGeometry.TopGap;

    // ------------------------------------------------------------------ palette support
    private PaletteViewModel? _palette;
    public PaletteViewModel Palette => _palette ??= new PaletteViewModel(this);

    /// <summary>Opens the dashboard on the current tab (used by palette commands and the tray).</summary>
    public void OpenDashboard()
    {
        if (!IsExpanded) Send(IslandEvent.ToggleExpanded);
    }

    public void CopyClipboardItem(Pillar.Core.Clipboard.ClipboardItem item) => _clipboardMonitor.CopyBack(item);

    // ------------------------------------------------------------------ reset confirmation
    private bool _resetArmed;
    private System.Windows.Threading.DispatcherTimer? _resetTimer;
    public string ResetLabel => Loc.T(_resetArmed ? "resetConfirm" : "reset");
    public System.Windows.Input.ICommand ResetWithConfirm => new RelayCommand(() =>
    {
        if (!_resetArmed)
        {
            _resetArmed = true; Raise(nameof(ResetLabel));
            _resetTimer ??= new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromSeconds(3) };
            _resetTimer.Tick -= DisarmReset; _resetTimer.Tick += DisarmReset; _resetTimer.Start();
            return;
        }
        DisarmReset(null, EventArgs.Empty);
        ResetSettings.Execute(null);
    });
    private void DisarmReset(object? s, EventArgs e) { _resetTimer?.Stop(); _resetArmed = false; Raise(nameof(ResetLabel)); }

    // ------------------------------------------------------------------ header actions
    private bool? _micMuted, _outputMuted;
    public bool MicMuted => _micMuted == true;
    public bool OutputMuted => _outputMuted == true;
    public string MicGlyph => MicMuted ? "" : "";
    public string SoundGlyph => OutputMuted ? "" : "";

    public System.Windows.Input.ICommand ToggleMic => new RelayCommand(() =>
    {
        _micMuted = AudioControl.ToggleMute(microphone: true) ?? _micMuted;
        Raise(nameof(MicMuted)); Raise(nameof(MicGlyph));
    });
    public System.Windows.Input.ICommand ToggleSound => new RelayCommand(() =>
    {
        _outputMuted = AudioControl.ToggleMute(microphone: false) ?? _outputMuted;
        Raise(nameof(OutputMuted)); Raise(nameof(SoundGlyph));
    });
    public System.Windows.Input.ICommand CollapseNow => new RelayCommand(Collapse);
    public System.Windows.Input.ICommand OpenPalette => new RelayCommand(() => PaletteRequested?.Invoke());
    public event Action? PaletteRequested;
    public void RefreshMuteStates()
    {
        _micMuted = AudioControl.IsMuted(microphone: true);
        _outputMuted = AudioControl.IsMuted(microphone: false);
        Raise(nameof(MicMuted)); Raise(nameof(MicGlyph)); Raise(nameof(OutputMuted)); Raise(nameof(SoundGlyph));
    }

    // ------------------------------------------------------------------ gestures
    /// <summary>A recognized two-finger swipe. Left goes to the next tab; "reverse" flips it for touchpads set the other way.</summary>
    public void HandleSwipe(SwipeDirection direction)
    {
        if (_settings.ReverseSwipes)
            direction = direction switch { SwipeDirection.Left => SwipeDirection.Right, SwipeDirection.Right => SwipeDirection.Left, SwipeDirection.Up => SwipeDirection.Down, _ => SwipeDirection.Up };
        if (IsMediaMode)
        {
            // Swiping the banner changes track, like swiping the album art on the Mac.
            if (direction == SwipeDirection.Left) NextTrack.Execute(null);
            else if (direction == SwipeDirection.Right) PreviousTrack.Execute(null);
            return;
        }
        if (IsExpanded)
        {
            if (OnboardingActive) return;
            if (direction is SwipeDirection.Left or SwipeDirection.Right && _settings.SwipeBetweenTabs)
            {
                var i = Array.IndexOf(TabOrder, Tab.ToString()) + (direction == SwipeDirection.Left ? 1 : -1);
                if (i >= 0 && i < TabOrder.Length) Tab = Enum.Parse<IslandTab>(TabOrder[i]);
            }
            // Up closes, except on tabs whose content scrolls vertically.
            else if (direction == SwipeDirection.Up && _settings.SwipeToOpen && Tab is not (IslandTab.Clipboard or IslandTab.Settings)) Collapse();
        }
        else if (direction == SwipeDirection.Down && _settings.SwipeToOpen) Send(IslandEvent.ToggleExpanded);
    }

    // ------------------------------------------------------------------ onboarding
    private bool _onboardingActive;
    private int _onboardingStep;
    public const int OnboardingSteps = 4;
    public bool OnboardingActive { get => _onboardingActive; private set { if (Set(ref _onboardingActive, value)) Raise(nameof(DashboardVisible)); } }
    public bool DashboardVisible => !OnboardingActive;
    public int OnboardingStep
    {
        get => _onboardingStep;
        set
        {
            if (!Set(ref _onboardingStep, Math.Clamp(value, 0, OnboardingSteps - 1))) return;
            Raise(nameof(IsStep0)); Raise(nameof(IsStep1)); Raise(nameof(IsStep2)); Raise(nameof(IsStep3));
            Raise(nameof(CanGoBack)); Raise(nameof(NextLabel));
        }
    }
    public bool IsStep0 => OnboardingStep == 0;
    public bool IsStep1 => OnboardingStep == 1;
    public bool IsStep2 => OnboardingStep == 2;
    public bool IsStep3 => OnboardingStep == 3;
    public bool CanGoBack => OnboardingStep > 0;
    public string NextLabel => Loc.T(OnboardingStep == 0 ? "getStarted" : OnboardingStep == OnboardingSteps - 1 ? "startUsing" : "continue");

    /// <summary>Shows the welcome tour and keeps the island open until it is finished or skipped.</summary>
    public void StartOnboarding()
    {
        OnboardingStep = 0;
        OnboardingActive = true;
        Tab = IslandTab.Home;
        Send(IslandEvent.ToggleExpanded);
    }

    public System.Windows.Input.ICommand OnboardingNext => new RelayCommand(() =>
    {
        if (OnboardingStep >= OnboardingSteps - 1) FinishOnboarding(); else OnboardingStep++;
    });
    public System.Windows.Input.ICommand OnboardingRestart => new RelayCommand(StartOnboarding);
    public System.Windows.Input.ICommand OnboardingBack => new RelayCommand(() => OnboardingStep--);
    public System.Windows.Input.ICommand OnboardingSkip => new RelayCommand(FinishOnboarding);

    public void FinishOnboarding()
    {
        OnboardingActive = false;
        ApplySettings(s => s with { OnboardingCompleted = true });
        Collapse();
    }
}
