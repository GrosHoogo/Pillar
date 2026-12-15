using System.IO;

namespace Pillar.App.Services;

public sealed record AppEntry(string Name, string Path);

/// <summary>Start-menu shortcuts, listed once on first use of the palette. Nothing is launched without the user choosing it.</summary>
public sealed class AppIndex
{
    private IReadOnlyList<AppEntry>? _entries;

    public IReadOnlyList<AppEntry> Entries => _entries ??= Build();

    private static IReadOnlyList<AppEntry> Build()
    {
        var roots = new[]
        {
            Environment.GetFolderPath(Environment.SpecialFolder.CommonStartMenu),
            Environment.GetFolderPath(Environment.SpecialFolder.StartMenu),
        };
        var list = new Dictionary<string, AppEntry>(StringComparer.OrdinalIgnoreCase);
        foreach (var root in roots.Where(Directory.Exists))
        {
            try
            {
                foreach (var file in Directory.EnumerateFiles(Path.Combine(root, "Programs"), "*.lnk", SearchOption.AllDirectories))
                {
                    var name = Path.GetFileNameWithoutExtension(file);
                    if (name.Contains("uninstall", StringComparison.OrdinalIgnoreCase)) continue;
                    list.TryAdd(name, new AppEntry(name, file));
                }
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        }
        return list.Values.OrderBy(a => a.Name, StringComparer.OrdinalIgnoreCase).ToList();
    }
}
