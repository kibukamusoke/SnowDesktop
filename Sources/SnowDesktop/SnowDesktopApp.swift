import SwiftUI

@main
struct SnowDesktopApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        MenuBarExtra {
            MenuView().environmentObject(state)
        } label: {
            Image(systemName: state.enabled ? state.displayedEffect.symbol : "cloud.sun")
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuView: View {
    @EnvironmentObject var state: AppState
    @State private var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Divider()
            locationSearch
            Divider()
            controls
            if let error = state.errorMessage {
                Text(error).font(.caption).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            Button("Quit SnowDesktop") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .padding(14)
        .frame(width: 300)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: state.displayedEffect.symbol)
                .font(.system(size: 26))
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.location?.name ?? "No location set").font(.headline)
                if let c = state.conditions {
                    Text("\(c.effect.label) · \(Int(c.temperature.rounded()))°C · wind \(Int(c.windSpeed.rounded())) km/h")
                        .font(.caption)
                    (Text("Updated ") + Text(c.fetchedAt, style: .relative) + Text(" ago"))
                        .font(.caption2).foregroundStyle(.secondary)
                } else if state.location == nil {
                    Text("Search for a city below").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if state.isLoading {
                ProgressView().controlSize(.small)
            } else {
                Button { Task { await state.refresh() } } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .disabled(state.location == nil)
                .help("Refresh weather now")
            }
        }
    }

    private var locationSearch: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Search city…", text: $query)
                .textFieldStyle(.roundedBorder)
                .onSubmit { Task { await state.search(query) } }
            ForEach(state.searchResults) { r in
                Button {
                    state.select(r)
                    query = ""
                } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(r.name)
                        if !r.detail.isEmpty {
                            Text(r.detail).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Effect", selection: $state.overrideEffect) {
                Text("Live weather").tag(WeatherEffect?.none)
                Divider()
                ForEach(WeatherEffect.allCases) { e in
                    Label(e.label, systemImage: e.symbol).tag(Optional(e))
                }
            }
            HStack {
                Text("Intensity")
                Slider(value: $state.intensity, in: 0.2...2.5)
            }
            Toggle("Show effect", isOn: $state.enabled)
            HStack {
                Toggle("Snow piles up", isOn: $state.pileEnabled)
                Spacer()
                Button("Shovel") { state.overlay.clearPile() }
                    .disabled(!state.pileEnabled)
                    .help("Clear the snow pile")
            }
            Toggle("Draw over app windows", isOn: $state.aboveWindows)
            Toggle("Pause in Low Power Mode", isOn: $state.pauseOnLowPower)
            Toggle("Launch at login", isOn: Binding(
                get: { state.launchAtLogin },
                set: { state.setLaunchAtLogin($0) }
            ))
        }
    }
}
