using System.IO;
using Pillar.Core.AIUsage;

namespace Pillar.App.Services;

/// <summary>Reads token counts from Claude Code's local transcripts, on demand only (never in the background).</summary>
public static class ClaudeUsageScanner
{
    public static string ProjectsPath => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".claude", "projects");

    /// <summary>Null when Claude Code has no logs on this PC.</summary>
    public static UsageSummary? Load(DateTimeOffset now)
    {
        if (!Directory.Exists(ProjectsPath)) return null;
        var cutoff = now.AddDays(-8).UtcDateTime;
        var records = new List<UsageRecord>();
        try
        {
            foreach (var file in Directory.EnumerateFiles(ProjectsPath, "*.jsonl", SearchOption.AllDirectories))
            {
                try
                {
                    if (File.GetLastWriteTimeUtc(file) < cutoff) continue;
                    // Share read/write: Claude Code may be appending to the file right now.
                    using var stream = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
                    using var reader = new StreamReader(stream);
                    while (reader.ReadLine() is { } line)
                        if (ClaudeCodeLogParser.Parse(line) is { } r) records.Add(r);
                }
                catch (IOException) { }
                catch (UnauthorizedAccessException) { }
            }
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return null; }
        return UsageAggregator.Summarize(records, now);
    }
}
