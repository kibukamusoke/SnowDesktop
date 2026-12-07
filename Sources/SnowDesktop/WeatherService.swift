import Foundation

/// Open-Meteo client: free, no API key. https://open-meteo.com
enum WeatherService {
    enum ServiceError: LocalizedError {
        case badResponse(Int)
        var errorDescription: String? {
            switch self {
            case .badResponse(let code): return "Weather service returned HTTP \(code)"
            }
        }
    }

    static func searchLocations(_ query: String) async throws -> [GeoResult] {
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        c.queryItems = [
            URLQueryItem(name: "name", value: query),
            URLQueryItem(name: "count", value: "8"),
            URLQueryItem(name: "language", value: "en"),
            URLQueryItem(name: "format", value: "json"),
        ]
        struct Response: Decodable { let results: [GeoResult]? }
        let data = try await fetch(c.url!)
        return try JSONDecoder().decode(Response.self, from: data).results ?? []
    }

    static func currentConditions(latitude: Double, longitude: Double) async throws -> WeatherConditions {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "current", value: "weather_code,temperature_2m,precipitation,wind_speed_10m,wind_direction_10m,is_day"),
            URLQueryItem(name: "timezone", value: "auto"),
        ]
        struct Response: Decodable {
            struct Current: Decodable {
                let weather_code: Int
                let temperature_2m: Double
                let precipitation: Double
                let wind_speed_10m: Double
                let wind_direction_10m: Double
                let is_day: Int
            }
            let current: Current
        }
        let data = try await fetch(c.url!)
        let cur = try JSONDecoder().decode(Response.self, from: data).current
        return WeatherConditions(
            code: cur.weather_code,
            temperature: cur.temperature_2m,
            precipitation: cur.precipitation,
            windSpeed: cur.wind_speed_10m,
            windDirection: cur.wind_direction_10m,
            isDay: cur.is_day == 1,
            fetchedAt: Date()
        )
    }

    private static func fetch(_ url: URL) async throws -> Data {
        var req = URLRequest(url: url)
        req.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw ServiceError.badResponse(http.statusCode)
        }
        return data
    }
}
