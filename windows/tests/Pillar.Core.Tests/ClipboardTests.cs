using Pillar.Core.Clipboard;

namespace Pillar.Core.Tests;

public class ClipboardTests
{
    private static ClipboardItem Text(string s, DateTimeOffset? at = null) =>
        new() { Kind = ClipboardClassifier.KindOf(s), Text = s, CopiedAt = at ?? DateTimeOffset.UtcNow };

    [Theory]
    [InlineData("https://example.com/a?b=1", ClipboardKind.Url)]
    [InlineData("example.com", ClipboardKind.Text)]
    [InlineData("a.b+c@example.org", ClipboardKind.Email)]
    [InlineData("#FF6F4E", ClipboardKind.Color)]
    [InlineData("rgb(10, 20, 30)", ClipboardKind.Color)]
    [InlineData("two\nlines", ClipboardKind.Text)]
    [InlineData("", ClipboardKind.Text)]
    public void ClassifiesCopiedText(string input, ClipboardKind expected) =>
        Assert.Equal(expected, ClipboardClassifier.KindOf(input));

    [Fact]
    public void DuplicatesMoveToTopKeepingFlags()
    {
        var s = new ClipboardStore();
        var a = s.Add(Text("alpha"));
        s.TogglePinned(a.Id);
        s.Add(Text("beta"));
        s.Add(Text("alpha"));
        Assert.Equal(new[] { "alpha", "beta" }, s.Items.Select(i => i.Text));
        Assert.True(s.Items[0].IsPinned);
    }

    [Fact]
    public void TrimKeepsPinnedAndFavorites()
    {
        var s = new ClipboardStore(limit: 2);
        var keep = s.Add(Text("keep"));
        s.TogglePinned(keep.Id);
        s.Add(Text("b")); s.Add(Text("c")); s.Add(Text("d"));
        Assert.Contains(s.Items, i => i.Text == "keep");
        Assert.Equal(2, s.Items.Count);
    }

    [Fact]
    public void SearchMatchesTextSourceAndOcrAndPutsPinnedFirst()
    {
        var s = new ClipboardStore();
        s.Add(Text("Invoice 42"));
        var img = s.Add(new ClipboardItem { Kind = ClipboardKind.Image, Text = "Image 10x10", SourceApp = "Snipping Tool" });
        s.SetRecognizedText(img.Id, "Total due: 1,200 EUR");
        Assert.Equal(new[] { img.Id }, s.Results("total due").Select(i => i.Id));
        Assert.Single(s.Results("snipping"));
        s.TogglePinned(s.Items.Last().Id);
        Assert.Equal("Invoice 42", s.Results().First().Text);
    }

    [Fact]
    public void ClearKeepsPinnedItems()
    {
        var s = new ClipboardStore();
        s.TogglePinned(s.Add(Text("pin")).Id);
        s.Add(Text("temp"));
        s.Clear();
        Assert.Equal(new[] { "pin" }, s.Items.Select(i => i.Text));
    }

    [Fact]
    public void PrivacyPolicySkipsPasswordManagersAndSensitiveFormats()
    {
        var p = new ClipboardPrivacyPolicy();
        Assert.False(p.ShouldRecord(@"C:\Program Files\KeePassXC\KeePassXC.exe", new[] { "Text" }));
        Assert.False(p.ShouldRecord("notepad.exe", new[] { "Text", "ExcludeClipboardContentFromMonitorProcessing" }));
        Assert.True(p.ShouldRecord("notepad.exe", new[] { "Text", "UnicodeText" }));
        Assert.True(p.ShouldRecord(null, Array.Empty<string>()));
    }
}
