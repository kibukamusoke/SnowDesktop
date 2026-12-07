import Foundation

/// The visual effects the overlay can render.
enum WeatherEffect: String, CaseIterable, Identifiable, Codable {
    case clear, cloudy, fog, drizzle, rain, snow, thunderstorm

    var id: String { rawValue }

    var label: String {
        switch self {
        case .clear: return "Clear"
        case .cloudy: return "Cloudy"
        case .fog: return "Fog"
        case .drizzle: return "Drizzle"
        case .rain: return "Rain"
        case .snow: return "Snow"
        case .thunderstorm: return "Thunderstorm"
        }
    }

    var symbol: String {
        switch self {
        case .clear: return "sun.max"
        case .cloudy: return "cloud"
        case .fog: return "cloud.fog"
        case .drizzle: return "cloud.drizzle"
        case .rain: return "cloud.rain"
        case .snow: return "cloud.snow"
        case .thunderstorm: return "cloud.bolt.rain"
        }
    }

    /// Maps WMO weather interpretation codes (as returned by Open-Meteo) to an effect.
    static func from(wmo code: Int) -> WeatherEffect {
        switch code {
        case 0, 1: return .clear
        case 2, 3: return .cloudy
        case 45, 48: return .fog
        case 51...57: return .drizzle
        case 61...67, 80...82: return .rain
        case 71...77, 85, 86: return .snow
        case 95...99: return .thunderstorm
        default: return .cloudy
        }
    }
}

struct WeatherConditions: Equatable {
    var code: Int
    var temperature: Double      // °C
    var precipitation: Double    // mm
    var windSpeed: Double        // km/h
    var windDirection: Double    // degrees, direction the wind blows FROM
    var isDay: Bool
    var fetchedAt: Date

    var effect: WeatherEffect { .from(wmo: code) }

    /// East–west wind component in km/h. Positive = blowing toward the east (screen right).
    var eastwardWind: Double {
        -windSpeed * sin(windDirection * .pi / 180)
    }

    /// How hard the effect should be, from the measured precipitation. ~1.0 = moderate.
    var suggestedIntensity: Double {
        switch effect {
        case .rain, .thunderstorm: return min(1.8, 0.45 + precipitation / 4)
        case .drizzle: return min(1.3, 0.6 + precipitation)
        case .snow: return min(1.8, 0.5 + precipitation / 2)
        default: return 1
        }
    }
}

struct SavedLocation: Codable, Equatable {
    var name: String
    var detail: String
    var latitude: Double
    var longitude: Double
}

struct GeoResult: Decodable, Identifiable, Hashable {
    let id: Int
    let name: String
    let latitude: Double
    let longitude: Double
    let country: String?
    let admin1: String?

    var detail: String {
        [admin1, country].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
