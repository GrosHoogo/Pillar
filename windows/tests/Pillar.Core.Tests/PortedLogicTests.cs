using Pillar.Core.AIUsage;
using Pillar.Core.Battery;
using Pillar.Core.Downloads;
using Pillar.Core.Island;
using Pillar.Core.Palette;
using Pillar.Core.Weather;

namespace Pillar.Core.Tests;

public class CalculatorTests
{
    [Theory]
    [InlineData("2+3*4", 14)]
    [InlineData("(2+3)*4", 20)]
    [InlineData("2^3^2", 512)]
    [InlineData("-3+5", 2)]
    [InlineData("10/4", 2.5)]
    [InlineData("10%4", 2)]
    [InlineData("sqrt(16)+abs(-2)", 6)]
    [InlineData("3×4÷2", 6)]
    [InlineData("1,5+1", 2.5)]
    public void Evaluates(string input, double expected) => Assert.Equal(expected, Calculator.Evaluate(input)!.Value, 9);

    [Theory]
    [InlineData("1/0")]
    [InlineData("2 3")]
    [InlineData("sqrt(-1)")]
    [InlineData("2+")]
    [InlineData("hello")]
    [InlineData("exec(1)")]
    public void RejectsInvalid(string input) => Assert.Null(Calculator.Evaluate(input));

    [Fact]
    public void DetectsExpressionsAndFormats()
    {
        Assert.True(Calculator.LooksLikeExpression("2+2"));
        Assert.False(Calculator.LooksLikeExpression("42"));
        Assert.False(Calculator.LooksLikeExpression("-5"));
        Assert.Equal("4", Calculator.Format(4));
        Assert.Equal("0.3333333333", Calculator.Format(1.0 / 3));
    }
}

public class PaletteTests
{
    [Fact]
    public void FuzzyPrefersPrefixAndTighterMatches()
    {
        var prefix = FuzzyMatcher.Score("set", "Settings")!.Value;
        var loose = FuzzyMatcher.Score("set", "Reset all things")!.Value;
        Assert.True(prefix > loose);
        Assert.Null(FuzzyMatcher.Score("xyz", "Settings"));
        Assert.Equal(0, FuzzyMatcher.Score("", "anything"));
    }

    [Fact]
    public void SearchEngineParsesKeywordAndEncodesQuery()
    {
        var (engine, query) = SearchEngine.Parse("g swift & actors", SearchEngine.Defaults)!.Value;
        Assert.Equal("g", engine.Keyword);
        Assert.Equal("swift & actors", query);
        Assert.Equal("https://www.google.com/search?q=swift%20%26%20actors", engine.UrlFor(query)!.AbsoluteUri);
        Assert.Null(SearchEngine.Parse("g", SearchEngine.Defaults));
        Assert.Null(SearchEngine.Parse("zz hello", SearchEngine.Defaults));
        Assert.Null(new SearchEngine("Bad", "b", "javascript:alert(%s)").UrlFor("x"));
        Assert.Null(new SearchEngine("Bad", "b", "https://example.com").UrlFor("x"));
    }

    [Fact]
    public void CustomCommandsRejectUnsafeTargets()
    {
        var json = """
            [ {"title":"Docs","target":"https://example.com"},
              {"title":"Shell","target":"cmd:/c calc"},
              {"title":"","target":"https://example.com"},
              {"title":"Folder","target":"C:\\Users\\Public"} ]
            """;
        var titles = CustomCommand.Parse(json).Select(c => c.Title).ToList();
        Assert.Contains("Docs", titles);
        Assert.DoesNotContain("Shell", titles);
        Assert.Single(titles, t => t == "Docs");
        Assert.Empty(CustomCommand.Parse("not json"));
    }

    [Fact]
    public void EngineMergesProvidersAndSortsByScore()
    {
        string? copied = null;
        var commands = new CommandsProvider();
        commands.Commands.Add(new PaletteCommand("settings", "Pillar Settings", "\uE713", () => { }));
        commands.Commands.Add(new PaletteCommand("clip", "Clipboard", "\uE77F", () => { }, Keywords: new[] { "history" }));
        var engine = new PaletteEngine { Providers = { commands, new CalculatorProvider(t => copied = t) } };

        var calc = engine.Search("2+2");
        Assert.Equal("calc", calc[0].Id);
        calc[0].Run();
        Assert.Equal("4", copied);

        Assert.Equal("clip", engine.Search("hist")[0].Id);
        Assert.Equal(2, engine.Search("").Count);
    }
}

public class WeatherTests
{
    private const string Sample = """
        {"utc_offset_seconds":3600,
         "current":{"temperature_2m":18.4,"weather_code":2,"is_day":1},
         "hourly":{"time":["2026-12-15T09:00","2026-12-15T10:00","2026-12-15T11:00","2026-12-15T12:00","2026-12-15T13:00","2026-12-15T14:00"],
                   "temperature_2m":[16,17,18,19,20,19],"weather_code":[1,2,2,3,3,61],"is_day":[1,1,1,1,1,1]},
         "daily":{"time":["2026-12-15","2026-12-16","2026-12-17","2026-12-18","2026-12-19"],
                  "weather_code":[2,3,61,0,0],"temperature_2m_max":[20,19,17,21,22],"temperature_2m_min":[11,10,9,12,13]}}
        """;

    [Fact]
    public void ParsesCurrentHoursAndDays()
    {
        var now = new DateTimeOffset(2026, 12, 15, 10, 30, 0, TimeSpan.FromHours(1));
        var f = OpenMeteo.Parse(Sample, now)!;
        Assert.Equal(18.4, f.Temperature);
        Assert.Equal(20, f.High);
        Assert.Equal(11, f.Low);
        Assert.Equal(4, f.Hours.Count);
        Assert.Equal(10, f.Hours[0].Time.Hour);   // 10:00 is within the last 59 minutes of 10:30
        Assert.Equal(4, f.Days.Count);
        Assert.Equal(TimeSpan.FromHours(1), f.UtcOffset);
    }

    [Fact]
    public void RejectsMalformedOrMismatchedResponses()
    {
        Assert.Null(OpenMeteo.Parse("{}", DateTimeOffset.Now));
        Assert.Null(OpenMeteo.Parse("nope", DateTimeOffset.Now));
        Assert.Null(OpenMeteo.Parse(Sample.Replace("[16,17,18,19,20,19]", "[16]"), DateTimeOffset.Now));
    }

    [Fact]
    public void UrlRoundsCoordinatesAndValidatesRange()
    {
        var url = OpenMeteo.Url(48.856613, 2.352222, fahrenheit: false)!;
        Assert.Contains("latitude=48.86", url.Query);
        Assert.Contains("longitude=2.35", url.Query);
        Assert.DoesNotContain("48.856", url.Query);
        Assert.Contains("temperature_unit=celsius", url.Query);
        Assert.Contains("fahrenheit", OpenMeteo.Url(0, 0, true)!.Query);
        Assert.Null(OpenMeteo.Url(91, 0, false));
        Assert.Null(OpenMeteo.Url(0, 181, false));
    }

    [Fact]
    public void CodesHaveDescriptionsAndGlyphs()
    {
        Assert.Equal("Clear", WeatherCode.Description(0));
        Assert.Equal("Thunderstorm", WeatherCode.Description(96));
        Assert.NotEqual(WeatherCode.Glyph(0, true), WeatherCode.Glyph(0, false));
    }
}

public class ClaudeUsageTests
{
    private static string Line(string ts, string id, string req, int input, int output, string model = "claude-x") =>
        "{\"timestamp\":\"TS\",\"requestId\":\"REQ\",\"message\":{\"id\":\"ID\",\"model\":\"MODEL\",\"usage\":{\"input_tokens\":IN,\"output_tokens\":OUT,\"cache_read_input_tokens\":0}}}"
            .Replace("TS", ts).Replace("REQ", req).Replace("ID", id).Replace("MODEL", model)
            .Replace("IN,", input + ",").Replace("OUT,", output + ",");

    [Fact]
    public void ParsesTokensOnlyAndSkipsUnknownLines()
    {
        var r = ClaudeCodeLogParser.Parse(Line("2026-12-15T09:15:00.123Z", "m1", "r1", 100, 50))!;
        Assert.Equal(150, r.Usage.Total);
        Assert.Equal("m1:r1", r.Key);
        Assert.Null(ClaudeCodeLogParser.Parse("""{"type":"summary"}"""));
        Assert.Null(ClaudeCodeLogParser.Parse("garbage"));
        Assert.Null(ClaudeCodeLogParser.Parse(Line("2026-12-15T09:15:00Z", "m", "r", 0, 0)));
    }

    [Fact]
    public void SummarizesDedupesAndFindsTheOpenBlock()
    {
        var now = new DateTimeOffset(2026, 12, 15, 11, 0, 0, TimeSpan.Zero);
        var records = new[]
        {
            Line("2026-12-15T09:15:00Z", "m1", "r1", 100, 50),
            Line("2026-12-15T09:15:00Z", "m1", "r1", 100, 50),   // duplicate
            Line("2026-12-14T08:00:00Z", "m2", "r2", 10, 10),
            Line("2026-12-01T08:00:00Z", "m3", "r3", 999, 999),  // outside the 7 days
        }.Select(ClaudeCodeLogParser.Parse).Select(r => r!).ToList();

        var s = UsageAggregator.Summarize(records, now, TimeZoneInfo.Utc);
        Assert.Equal(3, s.RecordCount);
        Assert.Equal(150, s.Today.Total);
        Assert.Equal(170, s.Last7Days.Total);
        Assert.Equal(7, s.Days.Count);
        Assert.Equal(new DateTimeOffset(2026, 12, 15, 9, 0, 0, TimeSpan.Zero), s.Block!.Start);
        Assert.Equal(new DateTimeOffset(2026, 12, 15, 14, 0, 0, TimeSpan.Zero), s.Block.End);
    }

    [Fact]
    public void ExpiredBlockIsNotReported()
    {
        var rec = ClaudeCodeLogParser.Parse(Line("2026-12-15T01:00:00Z", "m", "r", 5, 5))!;
        Assert.Null(UsageAggregator.CurrentBlock(new[] { rec }, new DateTimeOffset(2026, 12, 15, 9, 0, 0, TimeSpan.Zero)));
    }
}

public class ClaudeLimitsTests
{
    [Fact]
    public void ParsesCredentialsAndLimits()
    {
        var creds = ClaudeLimitsParser.Credentials("""{"claudeAiOauth":{"accessToken":"tok","expiresAt":1800000000000,"subscriptionType":"max"}}""")!;
        Assert.Equal("tok", creds.AccessToken);
        Assert.Equal("max", creds.Plan);
        Assert.Equal(DateTimeOffset.FromUnixTimeMilliseconds(1800000000000), creds.ExpiresAt);
        Assert.Null(ClaudeLimitsParser.Credentials("""{"claudeAiOauth":{"accessToken":""}}"""));
        Assert.Null(ClaudeLimitsParser.Credentials("nope"));

        var limits = ClaudeLimitsParser.Limits(
            """{"five_hour":{"utilization":12.5,"resets_at":"2026-12-15T14:00:00.123456+00:00"},"seven_day":{"utilization":140},"unknown":1}""",
            "max", DateTimeOffset.UnixEpoch)!;
        Assert.Equal(12.5, limits.FiveHour!.Utilization);
        Assert.NotNull(limits.FiveHour.ResetsAt);
        Assert.Equal(1.0, limits.Weekly!.Fraction);       // clamped
        Assert.Null(limits.WeeklyOpus);
        Assert.Null(ClaudeLimitsParser.Limits("{}", null, DateTimeOffset.UnixEpoch));
    }
}

public class SwipeAndBatteryAndDownloadTests
{
    [Fact]
    public void SwipeFiresOncePerGestureAndRespectsDominance()
    {
        var r = new SwipeRecognizer(threshold: 50);
        r.Begin();
        Assert.Null(r.Add(-20, 0, 0.0));
        Assert.Equal(SwipeDirection.Left, r.Add(-40, 0, 0.1));
        Assert.Null(r.Add(-100, 0, 0.2));            // already fired
        r.End();
        r.Begin();
        Assert.Null(r.Add(60, 55, 0.3));              // diagonal: neither axis dominates
        Assert.Null(r.Add(60, 0, 0.35));              // inside the cooldown
        r.End();
        r.Begin();
        Assert.Equal(SwipeDirection.Down, r.Add(0, 80, 1.0));
        Assert.Equal(55, GestureThresholds.For(GestureSensitivity.Medium));
    }

    [Fact]
    public void BatteryEventsFireOnceAndRecover()
    {
        var d = new BatteryEventDetector();
        Assert.Empty(d.Ingest(new(50, false, false, false)));                       // baseline
        Assert.Equal(BatteryEventKind.Low, d.Ingest(new(19, false, false, false)).Single().Kind);
        Assert.Empty(d.Ingest(new(18, false, false, false)));                       // no repeat
        Assert.Equal(BatteryEventKind.Critical, d.Ingest(new(9, false, false, false)).Single().Kind);
        var plug = d.Ingest(new(9, true, true, false));
        Assert.Contains(plug, e => e.Kind == BatteryEventKind.PluggedIn);
        Assert.Contains(plug, e => e.Kind == BatteryEventKind.Recovered);
        Assert.Contains(d.Ingest(new(100, true, false, true)), e => e.Kind == BatteryEventKind.FullyCharged);
        Assert.Contains(d.Ingest(new(100, false, false, true)), e => e.Kind == BatteryEventKind.Unplugged);
    }

    [Fact]
    public void DownloadsStartCompleteAndCancel()
    {
        var t = new DownloadTracker();
        var started = t.Ingest(new HashSet<string> { "movie.mp4.crdownload", "a.txt" });
        Assert.Equal(new DownloadEvent(DownloadEventKind.Started, "movie.mp4"), started.Single());
        Assert.Empty(t.Ingest(new HashSet<string> { "movie.mp4.crdownload" }));
        Assert.Equal(DownloadEventKind.Completed, t.Ingest(new HashSet<string> { "movie.mp4" }).Single().Kind);
        t.Ingest(new HashSet<string> { "x.zip.part" });
        Assert.Equal(DownloadEventKind.Cancelled, t.Ingest(new HashSet<string>()).Single().Kind);
        Assert.Null(DownloadTracker.BaseNameOfPartial(".crdownload"));
        Assert.Null(DownloadTracker.BaseNameOfPartial("notes.txt"));
    }
}
