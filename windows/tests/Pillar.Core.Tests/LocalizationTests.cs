using System.Text.RegularExpressions;
using Pillar.Core.Localization;
using Pillar.Core.Settings;
using Xunit;

namespace Pillar.Core.Tests;

public class LocalizationTests
{
    [Fact]
    public void EnglishAndFrenchHaveTheSameIds()
    {
        Assert.Empty(Strings.En.Keys.Except(Strings.Fr.Keys));
        Assert.Empty(Strings.Fr.Keys.Except(Strings.En.Keys));
    }

    [Fact]
    public void NoTranslationIsEmpty()
    {
        Assert.All(Strings.En, kv => Assert.False(string.IsNullOrWhiteSpace(kv.Value), kv.Key));
        Assert.All(Strings.Fr, kv => Assert.False(string.IsNullOrWhiteSpace(kv.Value), kv.Key));
    }

    [Fact]
    public void EveryIdUsedByTheAppExists()
    {
        var appDir = FindAppDirectory();
        var used = new HashSet<string>();
        foreach (var file in Directory.EnumerateFiles(appDir, "*.xaml", SearchOption.AllDirectories))
            foreach (Match m in Regex.Matches(File.ReadAllText(file), @"\[(\w+)\],\s*Source=\{StaticResource Loc\}")) used.Add(m.Groups[1].Value);
        foreach (var file in Directory.EnumerateFiles(appDir, "*.cs", SearchOption.AllDirectories))
        {
            if (file.Contains($"{Path.DirectorySeparatorChar}obj{Path.DirectorySeparatorChar}")) continue;
            var text = File.ReadAllText(file);
            foreach (Match call in Regex.Matches(text, @"Loc\.T\(([^;]*?)\)\s*[;,)]"))
                foreach (Match id in Regex.Matches(call.Groups[1].Value, "\"(\\w+)\"")) used.Add(id.Groups[1].Value);
            // Ids handed to ModuleRow(...) and ActivityAction labels are looked up later.
            foreach (Match m in Regex.Matches(text, "new\\(\"\\w+\", \"[^\"]*\", \"(\\w+)\", \"(\\w+)\", this\\)")) { used.Add(m.Groups[1].Value); used.Add(m.Groups[2].Value); }
        }
        // Weather descriptions are looked up as "w" + description without spaces.
        for (var code = 0; code <= 99; code++) used.Add("w" + Pillar.Core.Weather.WeatherCode.Description(code).Replace(" ", ""));
        used.Remove("w"); used.Remove("t"); used.Remove("HH");   // fragments of format strings, not ids

        var missing = used.Where(id => !Strings.En.ContainsKey(id)).OrderBy(id => id).ToList();
        Assert.True(missing.Count == 0, "Missing UI strings: " + string.Join(", ", missing));
    }

    [Fact]
    public void LanguageResolution()
    {
        Assert.Equal("fr", Strings.ResolveCode(AppLanguage.System, "fr"));
        Assert.Equal("en", Strings.ResolveCode(AppLanguage.System, "de"));
        Assert.Equal("fr", Strings.ResolveCode(AppLanguage.French, "en"));
        Assert.Equal("en", Strings.ResolveCode(AppLanguage.English, "fr"));
    }

    private static string FindAppDirectory()
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir is not null && !Directory.Exists(Path.Combine(dir.FullName, "src", "Pillar.App"))) dir = dir.Parent;
        Assert.NotNull(dir);
        return Path.Combine(dir!.FullName, "src", "Pillar.App");
    }
}
