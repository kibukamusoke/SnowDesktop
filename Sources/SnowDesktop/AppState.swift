import AppKit
import ServiceManagement
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    // Weather
    @Published private(set) var location: SavedLocation? = nil
    @Published private(set) var conditions: WeatherConditions? = nil
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String? = nil
    @Published private(set) var searchResults: [GeoResult] = []

    // Settings
    @Published var overrideEffect: WeatherEffect? = nil { didSet { apply() } }   // nil = live weather
    @Published var intensity: Double { didSet { defaults.set(intensity, forKey: Keys.intensity); apply() } }
    @Published var enabled: Bool { didSet { defaults.set(enabled, forKey: Keys.enabled); apply() } }
    @Published var aboveWindows: Bool {
        didSet { defaults.set(aboveWindows, forKey: Keys.above); overlay.setAboveWindows(aboveWindows) }
    }
    @Published var pileEnabled: Bool {
        didSet { defaults.set(pileEnabled, forKey: Keys.pile); overlay.setPileEnabled(pileEnabled) }
    }
    @Published var pauseOnLowPower: Bool {
        didSet { defaults.set(pauseOnLowPower, forKey: Keys.lowPower); overlay.pauseOnLowPower = pauseOnLowPower }
    }

    let overlay = OverlayController()
    private let defaults = UserDefaults.standard
    private var timer: Timer?
    private static let refreshInterval: TimeInterval = 15 * 60

    private enum Keys {
        static let location = "location", intensity = "intensity", enabled = "enabled"
        static let above = "aboveWindows", lowPower = "pauseOnLowPower", pile = "snowPile"
    }

    init() {
        defaults.register(defaults: [Keys.intensity: 1.0, Keys.enabled: true,
                                     Keys.above: false, Keys.lowPower: true, Keys.pile: true])
        pileEnabled = defaults.bool(forKey: Keys.pile)
        intensity = defaults.double(forKey: Keys.intensity)
        enabled = defaults.bool(forKey: Keys.enabled)
        aboveWindows = defaults.bool(forKey: Keys.above)
        pauseOnLowPower = defaults.bool(forKey: Keys.lowPower)
        if let data = defaults.data(forKey: Keys.location) {
            location = try? JSONDecoder().decode(SavedLocation.self, from: data)
        }
        // Wait until the app has finished launching before creating windows.
        Task { @MainActor in self.start() }
    }

    /// The effect shown in the menu bar (what the weather is, or the override).
    var displayedEffect: WeatherEffect { overrideEffect ?? conditions?.effect ?? .clear }

    var launchAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    private func start() {
        guard SingleInstance.ensure() else { return }    // another copy is already running
        NSApp.setActivationPolicy(.accessory)   // no Dock icon, even when run from Xcode
        if Installer.runFirstLaunchChecks() { return }   // relaunching from /Applications
        objectWillChange.send()                          // launch-at-login state may have changed
        overlay.pauseOnLowPower = pauseOnLowPower
        overlay.setPileEnabled(pileEnabled)
        overlay.onWake = { [weak self] in Task { await self?.refresh() } }
        overlay.start(aboveWindows: aboveWindows)
        apply()

        timer = Timer.scheduledTimer(withTimeInterval: Self.refreshInterval, repeats: true) { [weak self] _ in
            Task { await self?.refresh() }
        }
        Task { await refresh() }
    }

    func apply() {
        let effect = enabled ? displayedEffect : .clear
        var live = 1.0
        var wind = 8.0
        if let c = conditions {
            wind = c.eastwardWind
            if overrideEffect == nil { live = c.suggestedIntensity }
        }
        overlay.apply(SceneParams(effect: effect,
                                  intensity: CGFloat(live * intensity),
                                  wind: CGFloat(wind),
                                  temperature: conditions.map { CGFloat($0.temperature) }))
    }

    func refresh() async {
        guard let loc = location else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            conditions = try await WeatherService.currentConditions(latitude: loc.latitude,
                                                                    longitude: loc.longitude)
            errorMessage = nil
            apply()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func search(_ query: String) async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { searchResults = []; return }
        do {
            searchResults = try await WeatherService.searchLocations(q)
            errorMessage = searchResults.isEmpty ? "No places found for “\(q)”" : nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func select(_ result: GeoResult) {
        let loc = SavedLocation(name: result.name, detail: result.detail,
                                latitude: result.latitude, longitude: result.longitude)
        location = loc
        conditions = nil
        searchResults = []
        if let data = try? JSONEncoder().encode(loc) { defaults.set(data, forKey: Keys.location) }
        Task { await refresh() }
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            errorMessage = nil
        } catch {
            errorMessage = "Launch at login: \(error.localizedDescription). Move the app to /Applications and try again."
        }
        objectWillChange.send()
    }
}
