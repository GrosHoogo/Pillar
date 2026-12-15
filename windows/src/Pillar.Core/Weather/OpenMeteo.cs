using System.Globalization;
using System.Text.Json;

namespace Pillar.Core.Weather;

public sealed record WeatherHour(DateTimeOffset Time, double Temperature, int Code, bool IsDay);
public sealed record WeatherDay(DateTimeOffset Date, int Code, double High, double Low);

/// <summary>Forecast shown on the weather card, built from an Open-Meteo response (https://open-meteo.com).</summary>
public sealed record WeatherForecast(double Temperature, int Code, bool IsDay, double High, double Low,
    IReadOnlyList<WeatherHour> Hours, IReadOnlyList<WeatherDay> Days, TimeSpan UtcOffset);

public static class OpenMeteo
{
    /// <summary>Coordinates are rounded to 2 decimals (about 1 km) before leaving the device.</summary>
    public static Uri? Url(double latitude, double longitude, bool fahrenheit)
    {
        if (latitude is < -90 or > 90 || longitude is < -180 or > 180 || double.IsNaN(latitude) || double.IsNaN(longitude)) return null;
        static string R(double v) => (Math.Round(v * 100, MidpointRounding.AwayFromZero) / 100).ToString("0.00", CultureInfo.InvariantCulture);
        var query = string.Join('&', new[]
        {
            $"latitude={R(latitude)}", $"longitude={R(longitude)}",
            "current=temperature_2m,weather_code,is_day",
            "hourly=temperature_2m,weather_code,is_day",
            "daily=weather_code,temperature_2m_max,temperature_2m_min",
            "timezone=auto", "forecast_days=5",
            $"temperature_unit={(fahrenheit ? "fahrenheit" : "celsius")}",
        });
        return new Uri("https://api.open-meteo.com/v1/forecast?" + query);
    }

    public static WeatherForecast? Parse(string json, DateTimeOffset now)
    {
        try
        {
            using var doc = JsonDocument.Parse(json);
            var root = doc.RootElement;
            if (!root.TryGetProperty("utc_offset_seconds", out var off) || !off.TryGetInt32(out var offset)) return null;
            var tz = TimeSpan.FromSeconds(offset);
            var current = root.GetProperty("current");
            var temp = current.GetProperty("temperature_2m").GetDouble();
            var code = current.GetProperty("weather_code").GetInt32();
            var hourly = root.GetProperty("hourly");
            var hTimes = hourly.GetProperty("time").EnumerateArray().Select(e => e.GetString() ?? "").ToArray();
            var hTemps = hourly.GetProperty("temperature_2m").EnumerateArray().Select(e => e.GetDouble()).ToArray();
            var hCodes = hourly.GetProperty("weather_code").EnumerateArray().Select(e => e.GetInt32()).ToArray();
            int[]? hDay = hourly.TryGetProperty("is_day", out var hd) ? hd.EnumerateArray().Select(e => e.GetInt32()).ToArray() : null;
            var daily = root.GetProperty("daily");
            var dTimes = daily.GetProperty("time").EnumerateArray().Select(e => e.GetString() ?? "").ToArray();
            var dCodes = daily.GetProperty("weather_code").EnumerateArray().Select(e => e.GetInt32()).ToArray();
            var dHigh = daily.GetProperty("temperature_2m_max").EnumerateArray().Select(e => e.GetDouble()).ToArray();
            var dLow = daily.GetProperty("temperature_2m_min").EnumerateArray().Select(e => e.GetDouble()).ToArray();
            if (hTimes.Length != hTemps.Length || hTimes.Length != hCodes.Length) return null;
            if (dTimes.Length == 0 || dTimes.Length != dCodes.Length || dTimes.Length != dHigh.Length || dTimes.Length != dLow.Length) return null;

            var hours = new List<WeatherHour>();
            for (var i = 0; i < hTimes.Length && hours.Count < 4; i++)
            {
                if (!DateTime.TryParseExact(hTimes[i], "yyyy-MM-dd'T'HH:mm", CultureInfo.InvariantCulture, DateTimeStyles.None, out var local)) continue;
                var t = new DateTimeOffset(local, tz);
                if (t < now.AddMinutes(-59)) continue;
                hours.Add(new WeatherHour(t, hTemps[i], hCodes[i], hDay is null || hDay[i] == 1));
            }
            var days = new List<WeatherDay>();
            for (var i = 0; i < dTimes.Length; i++)
            {
                if (!DateTime.TryParseExact(dTimes[i], "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d)) continue;
                days.Add(new WeatherDay(new DateTimeOffset(d, tz), dCodes[i], dHigh[i], dLow[i]));
            }
            if (days.Count == 0) return null;
            var isDay = !current.TryGetProperty("is_day", out var cd) || cd.GetInt32() != 0;
            return new WeatherForecast(temp, code, isDay, days[0].High, days[0].Low, hours, days.Take(4).ToList(), tz);
        }
        catch (Exception e) when (e is JsonException or KeyNotFoundException or InvalidOperationException or FormatException) { return null; }
    }
}

/// <summary>WMO weather interpretation codes to Segoe Fluent glyphs and short English descriptions.</summary>
public static class WeatherCode
{
    public static string Glyph(int code, bool isDay = true) => code switch
    {
        0 => isDay ? "" : "",          // sun / moon
        1 or 2 => isDay ? "" : "",      // partly cloudy
        45 or 48 => "",                       // fog
        >= 51 and <= 57 => "",                // drizzle
        61 or 63 or 65 or (>= 80 and <= 82) => "",   // rain
        66 or 67 => "",
        (>= 71 and <= 77) or 85 or 86 => "",  // snow
        >= 95 and <= 99 => "",                // storm
        _ => "",                              // cloud
    };

    public static string Description(int code) => code switch
    {
        0 => "Clear", 1 => "Mostly clear", 2 => "Partly cloudy", 3 => "Overcast",
        45 or 48 => "Fog", >= 51 and <= 57 => "Drizzle", >= 61 and <= 65 => "Rain",
        66 or 67 => "Freezing rain", >= 71 and <= 77 => "Snow", >= 80 and <= 82 => "Showers",
        85 or 86 => "Snow showers", >= 95 and <= 99 => "Thunderstorm", _ => "Cloudy",
    };
}
