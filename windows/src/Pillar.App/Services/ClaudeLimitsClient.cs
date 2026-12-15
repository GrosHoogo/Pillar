using System.IO;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using Pillar.Core.AIUsage;

namespace Pillar.App.Services;

public enum LimitsFailureKind { NotSignedIn, LoginExpired, TokenRejected, RateLimited, Unavailable }
public sealed record LimitsFailure(LimitsFailureKind Kind, TimeSpan? RetryAfter = null);

/// <summary>
/// Fetches the real usage limits of the signed-in Claude account. It reads the login Claude Code already saved in
/// <c>%USERPROFILE%\.claude\.credentials.json</c> and makes one request to api.anthropic.com. This endpoint is not a documented
/// public API and may change. The token stays in memory for the request: it is never written, logged or refreshed by Pillar.
/// </summary>
public static class ClaudeLimitsClient
{
    private static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(15) };
    private static readonly Uri Endpoint = new("https://api.anthropic.com/api/oauth/usage");

    public static string CredentialsPath => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".claude", ".credentials.json");

    public static async Task<(ClaudeLimits? Limits, LimitsFailure? Failure)> FetchAsync(CancellationToken ct = default)
    {
        string json;
        try { json = await File.ReadAllTextAsync(CredentialsPath, ct); }
        catch (Exception e) when (e is FileNotFoundException or DirectoryNotFoundException) { return (null, new(LimitsFailureKind.NotSignedIn)); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return (null, new(LimitsFailureKind.Unavailable)); }

        if (ClaudeLimitsParser.Credentials(json) is not { } creds) return (null, new(LimitsFailureKind.NotSignedIn));
        if (creds.ExpiresAt is { } expiry && expiry <= DateTimeOffset.UtcNow) return (null, new(LimitsFailureKind.LoginExpired));

        using var request = new HttpRequestMessage(HttpMethod.Get, Endpoint);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", creds.AccessToken);
        request.Headers.TryAddWithoutValidation("anthropic-beta", "oauth-2025-04-20");
        request.Headers.Accept.Add(new MediaTypeWithQualityHeaderValue("application/json"));
        request.Headers.UserAgent.ParseAdd("Pillar");
        try
        {
            using var response = await Http.SendAsync(request, ct);
            switch (response.StatusCode)
            {
                case HttpStatusCode.OK:
                    var limits = ClaudeLimitsParser.Limits(await response.Content.ReadAsStringAsync(ct), creds.Plan, DateTimeOffset.UtcNow);
                    return limits is null ? (null, new(LimitsFailureKind.Unavailable)) : (limits, null);
                case HttpStatusCode.Unauthorized or HttpStatusCode.Forbidden:
                    return (null, new(LimitsFailureKind.LoginExpired));
                case HttpStatusCode.TooManyRequests:
                    var wait = response.Headers.RetryAfter?.Delta ?? TimeSpan.FromMinutes(5);
                    return (null, new(LimitsFailureKind.RateLimited, TimeSpan.FromSeconds(Math.Clamp(wait.TotalSeconds, 60, 3600))));
                default:
                    return (null, new(LimitsFailureKind.Unavailable));
            }
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException) { return (null, new(LimitsFailureKind.Unavailable)); }
    }
}
