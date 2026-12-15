using System.Net.Http;
using Pillar.Core.NowPlaying;

namespace Pillar.App.Services;

/// <summary>Fetches synced lyrics from LRCLIB. Only called when the user opted in: it sends artist, title, album and duration.</summary>
public sealed class LyricsService
{
    private static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(8) };

    static LyricsService() =>
        Http.DefaultRequestHeaders.UserAgent.ParseAdd("Pillar/0.1 (+https://github.com/GrosHoogo/Pillar)");

    public async Task<IReadOnlyList<LyricLine>?> FetchAsync(string artist, string title, string album, double duration, CancellationToken ct)
    {
        try
        {
            var url = NowPlayingOnline.LrclibUrl(artist, title, album, duration > 0 ? duration : null);
            using var response = await Http.GetAsync(url, ct);
            if (!response.IsSuccessStatusCode) return null;
            return NowPlayingOnline.SyncedLyrics(await response.Content.ReadAsStringAsync(ct));
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException or OperationCanceledException) { return null; }
    }
}
