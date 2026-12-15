using Pillar.Core.NowPlaying;

namespace Pillar.Core.Tests;

public class LyricsTests
{
    [Fact]
    public void ParsesTimestampsAndSorts()
    {
        var lines = LrcParser.Parse("[00:12.50] second\n[00:01.00] first\r\n[01:00.00] third");
        Assert.Equal(new[] { "first", "second", "third" }, lines.Select(l => l.Text));
        Assert.Equal(new[] { 1.0, 12.5, 60.0 }, lines.Select(l => l.Time));
    }

    [Fact]
    public void RepeatedTimestampsAndMetadataAreHandled()
    {
        var lines = LrcParser.Parse("[ar:Someone]\n[00:05.00][00:20.00] chorus\n[bad] nope");
        Assert.Equal(2, lines.Count);
        Assert.All(lines, l => Assert.Equal("chorus", l.Text));
    }

    [Fact]
    public void CurrentIndexIsNullBeforeTheFirstLine()
    {
        var lines = LrcParser.Parse("[00:05.00] a\n[00:10.00] b");
        Assert.Null(LrcParser.CurrentIndex(lines, 1));
        Assert.Equal(0, LrcParser.CurrentIndex(lines, 5));
        Assert.Equal(0, LrcParser.CurrentIndex(lines, 9.9));
        Assert.Equal(1, LrcParser.CurrentIndex(lines, 100));
    }

    [Fact]
    public void LrclibUrlEscapesAndRoundsDuration()
    {
        var url = NowPlayingOnline.LrclibUrl("AC/DC", "Back In Black", "", 255.6);
        Assert.Equal("lrclib.net", url.Host);
        Assert.Contains("artist_name=AC%2FDC", url.Query);
        Assert.Contains("duration=256", url.Query);
        Assert.DoesNotContain("album_name", url.Query);
    }

    [Fact]
    public void SyncedLyricsParsesResponsesAndRejectsGarbage()
    {
        Assert.Single(NowPlayingOnline.SyncedLyrics("""{"syncedLyrics":"[00:01.00] hi"}""")!);
        Assert.Null(NowPlayingOnline.SyncedLyrics("""{"syncedLyrics":null}"""));
        Assert.Null(NowPlayingOnline.SyncedLyrics("not json"));
        Assert.Null(NowPlayingOnline.SyncedLyrics("""{"syncedLyrics":""}"""));
    }
}
