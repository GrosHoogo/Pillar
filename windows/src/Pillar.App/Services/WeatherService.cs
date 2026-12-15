using System.Net.Http;
using Pillar.Core.Weather;
using Windows.Devices.Geolocation;

namespace Pillar.App.Services;

public enum WeatherPhase { Off, Loading, Denied, Failed, Loaded }

/// <summary>Approximate location from Windows (asks permission) plus one request to open-meteo.com. Only used after opt-in.</summary>
public sealed class WeatherService
{
    private static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(10) };

    public async Task<(WeatherPhase Phase, WeatherForecast? Forecast)> LoadAsync(bool fahrenheit, CancellationToken ct)
    {
        try
        {
            var access = await Geolocator.RequestAccessAsync();
            if (access != GeolocationAccessStatus.Allowed) return (WeatherPhase.Denied, null);
            var locator = new Geolocator { DesiredAccuracyInMeters = 5000 };
            var position = await locator.GetGeopositionAsync(TimeSpan.FromHours(1), TimeSpan.FromSeconds(10)).AsTask(ct);
            var point = position.Coordinate.Point.Position;
            if (OpenMeteo.Url(point.Latitude, point.Longitude, fahrenheit) is not { } url) return (WeatherPhase.Failed, null);
            var json = await Http.GetStringAsync(url, ct);
            return OpenMeteo.Parse(json, DateTimeOffset.Now) is { } forecast ? (WeatherPhase.Loaded, forecast) : (WeatherPhase.Failed, null);
        }
        catch (UnauthorizedAccessException) { return (WeatherPhase.Denied, null); }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException or OperationCanceledException or System.Runtime.InteropServices.COMException)
        {
            return (WeatherPhase.Failed, null);
        }
    }
}
