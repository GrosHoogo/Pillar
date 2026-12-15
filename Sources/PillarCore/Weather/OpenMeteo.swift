import Foundation

/// Forecast shown on the weather card. Built from an Open-Meteo response (https://open-meteo.com).
public struct WeatherForecast: Equatable, Sendable {
    public struct Hour: Equatable, Sendable {
        public var time: Date; public var temperature: Double; public var code: Int; public var isDay: Bool
        public init(time: Date, temperature: Double, code: Int, isDay: Bool) {
            self.time = time; self.temperature = temperature; self.code = code; self.isDay = isDay
        }
    }
    public struct Day: Equatable, Sendable {
        public var date: Date; public var code: Int; public var high: Double; public var low: Double
        public init(date: Date, code: Int, high: Double, low: Double) {
            self.date = date; self.code = code; self.high = high; self.low = low
        }
    }

    public var temperature: Double
    public var code: Int
    public var isDay: Bool
    public var high: Double
    public var low: Double
    public var hours: [Hour]
    public var days: [Day]
    public var timeZone: TimeZone

    public init(temperature: Double, code: Int, isDay: Bool, high: Double, low: Double,
                hours: [Hour], days: [Day], timeZone: TimeZone) {
        self.temperature = temperature; self.code = code; self.isDay = isDay; self.high = high; self.low = low
        self.hours = hours; self.days = days; self.timeZone = timeZone
    }
}

public enum OpenMeteo {
    /// Coordinates are rounded to 2 decimals (~1 km) before leaving the device.
    public static func url(latitude: Double, longitude: Double, fahrenheit: Bool) -> URL? {
        func r(_ v: Double) -> String { String(format: "%.2f", (v * 100).rounded() / 100) }
        guard (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        c?.queryItems = [
            URLQueryItem(name: "latitude", value: r(latitude)),
            URLQueryItem(name: "longitude", value: r(longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
            URLQueryItem(name: "hourly", value: "temperature_2m,weather_code,is_day"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "5"),
            URLQueryItem(name: "temperature_unit", value: fahrenheit ? "fahrenheit" : "celsius"),
        ]
        return c?.url
    }

    public static func parse(_ data: Data, now: Date = Date()) -> WeatherForecast? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let offset = root["utc_offset_seconds"] as? Int, let tz = TimeZone(secondsFromGMT: offset),
              let current = root["current"] as? [String: Any],
              let temp = (current["temperature_2m"] as? NSNumber)?.doubleValue,
              let code = (current["weather_code"] as? NSNumber)?.intValue,
              let hourly = root["hourly"] as? [String: Any],
              let hTimes = hourly["time"] as? [String], let hTemps = hourly["temperature_2m"] as? [NSNumber],
              let hCodes = hourly["weather_code"] as? [NSNumber],
              let daily = root["daily"] as? [String: Any],
              let dTimes = daily["time"] as? [String], let dCodes = daily["weather_code"] as? [NSNumber],
              let dHigh = daily["temperature_2m_max"] as? [NSNumber], let dLow = daily["temperature_2m_min"] as? [NSNumber],
              hTimes.count == hTemps.count, hTimes.count == hCodes.count,
              dTimes.count == dCodes.count, dTimes.count == dHigh.count, dTimes.count == dLow.count,
              !dTimes.isEmpty else { return nil }
        let hIsDay = hourly["is_day"] as? [NSNumber]

        let hf = DateFormatter()
        hf.locale = Locale(identifier: "en_US_POSIX"); hf.timeZone = tz; hf.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX"); df.timeZone = tz; df.dateFormat = "yyyy-MM-dd"

        var hours: [WeatherForecast.Hour] = []
        for (i, s) in hTimes.enumerated() {
            guard let t = hf.date(from: s), t >= now.addingTimeInterval(-59 * 60) else { continue }
            hours.append(.init(time: t, temperature: hTemps[i].doubleValue, code: hCodes[i].intValue,
                               isDay: (hIsDay?[i].intValue ?? 1) == 1))
            if hours.count == 4 { break }
        }
        var days: [WeatherForecast.Day] = []
        for (i, s) in dTimes.enumerated() {
            guard let d = df.date(from: s) else { continue }
            days.append(.init(date: d, code: dCodes[i].intValue, high: dHigh[i].doubleValue, low: dLow[i].doubleValue))
        }
        guard let today = days.first else { return nil }
        return WeatherForecast(temperature: temp, code: code, isDay: (current["is_day"] as? NSNumber)?.intValue != 0,
                               high: today.high, low: today.low, hours: hours, days: Array(days.prefix(4)), timeZone: tz)
    }
}

/// WMO weather interpretation codes → SF Symbols and short English descriptions.
public enum WeatherCode {
    public static func symbol(_ code: Int, isDay: Bool = true) -> String {
        switch code {
        case 0: isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51...57: "cloud.drizzle.fill"
        case 61, 63, 65: "cloud.rain.fill"
        case 66, 67: "cloud.sleet.fill"
        case 71...77, 85, 86: "cloud.snow.fill"
        case 80...82: "cloud.heavyrain.fill"
        case 95...99: "cloud.bolt.rain.fill"
        default: "cloud.fill"
        }
    }

    public static func description(_ code: Int) -> String {
        switch code {
        case 0: "Clear"
        case 1: "Mostly clear"
        case 2: "Partly cloudy"
        case 3: "Overcast"
        case 45, 48: "Fog"
        case 51...57: "Drizzle"
        case 61...65: "Rain"
        case 66, 67: "Freezing rain"
        case 71...77: "Snow"
        case 80...82: "Showers"
        case 85, 86: "Snow showers"
        case 95...99: "Thunderstorm"
        default: "Cloudy"
        }
    }
}
