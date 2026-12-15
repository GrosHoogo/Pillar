using Pillar.Core.Persistence;
using Pillar.Core.Settings;

namespace Pillar.Core.Tests;

public class PersistenceTests : IDisposable
{
    private readonly string _dir = Path.Combine(Path.GetTempPath(), "pillar-tests-" + Guid.NewGuid());
    public void Dispose() { try { Directory.Delete(_dir, true); } catch (IOException) { } }

    [Fact]
    public void SettingsRoundTrip()
    {
        var store = new JsonFileStore<PillarSettings>("settings.json", _dir);
        Assert.Null(store.Load());
        store.Save(new PillarSettings { Theme = IslandTheme.Ocean, Scale = 1.2, ClipboardHistory = true });
        var loaded = store.Load()!;
        Assert.Equal(IslandTheme.Ocean, loaded.Theme);
        Assert.Equal(1.2, loaded.Scale);
        Assert.True(loaded.ClipboardHistory);
    }

    [Fact]
    public void OlderFilesWithMissingKeysFallBackToDefaults()
    {
        Directory.CreateDirectory(_dir);
        File.WriteAllText(Path.Combine(_dir, "settings.json"), """{"theme":"Forest"}""");
        var loaded = new JsonFileStore<PillarSettings>("settings.json", _dir).Load()!;
        Assert.Equal(IslandTheme.Forest, loaded.Theme);
        Assert.True(loaded.HoverToOpen);
        Assert.Equal(0.3, loaded.CollapseDelay);
    }

    [Fact]
    public void CorruptFileYieldsNullAndDeleteWorks()
    {
        Directory.CreateDirectory(_dir);
        File.WriteAllText(Path.Combine(_dir, "bad.json"), "{{{{");
        var store = new JsonFileStore<PillarSettings>("bad.json", _dir);
        Assert.Null(store.Load());
        store.Delete();
        Assert.False(File.Exists(store.FilePath));
    }
}
