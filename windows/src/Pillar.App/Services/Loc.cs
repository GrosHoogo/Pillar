using System.ComponentModel;
using System.Globalization;
using Pillar.Core.Localization;
using Pillar.Core.Settings;

namespace Pillar.App.Services;

/// <summary>
/// Runtime language switch. XAML binds to the indexer (<c>{Binding [home], Source={StaticResource Loc}}</c>) so every label
/// updates the moment the language changes; code uses <see cref="T"/>.
/// </summary>
public sealed class Loc : INotifyPropertyChanged
{
    public static Loc Instance { get; } = new();
    private string _code = Strings.ResolveCode(AppLanguage.System, CultureInfo.CurrentUICulture.TwoLetterISOLanguageName);

    public event PropertyChangedEventHandler? PropertyChanged;
    public string Code => _code;
    public string this[string id] => Strings.Get(_code, id);
    public static string T(string id) => Instance[id];
    public CultureInfo Culture => _code == "fr" ? new CultureInfo("fr-FR") : new CultureInfo("en-US");

    public void Apply(AppLanguage language)
    {
        var code = Strings.ResolveCode(language, CultureInfo.CurrentUICulture.TwoLetterISOLanguageName);
        if (code == _code) return;
        _code = code;
        PropertyChanged?.Invoke(this, new PropertyChangedEventArgs("Item[]"));
        PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(nameof(Code)));
    }
}
