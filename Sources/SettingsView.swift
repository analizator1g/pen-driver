// The settings window.
import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings = Settings.shared
    @ObservedObject var live = LiveState.shared

    var body: some View {
        Form {
            if !live.canControl || !live.canListen {
                Section {
                    Label("Pen Driver needs permission before the pen can work.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    if !live.canControl {
                        PermissionRow(title: "Accessibility — move the cursor and click", pane: "Privacy_Accessibility")
                    }
                    if !live.canListen {
                        PermissionRow(title: "Input Monitoring — read the tablet", pane: "Privacy_ListenEvent")
                    }
                }
            }

            Section(live.connected ? Tablet.name : "\(Tablet.name) — not connected") {
                TabletPreview(settings: settings, live: live)
                Picker("ExpressKeys", selection: $settings.keysOnRight) {
                    Text("On the left").tag(false)
                    Text("On the right").tag(true)
                }
                .pickerStyle(.segmented)
            }

            Section("Pen buttons") {
                Picker("Upper button", selection: $settings.upperButton) {
                    ForEach(ButtonAction.allCases) { Text($0.title).tag($0) }
                }
                Picker("Lower button", selection: $settings.lowerButton) {
                    ForEach(ButtonAction.allCases) { Text($0.title).tag($0) }
                }
                Picker("Eraser", selection: $settings.eraser) {
                    ForEach(EraserAction.allCases) { Text($0.title).tag($0) }
                }
            }

            Section {
                LabeledSlider(title: "Tip feel", value: $settings.tipFeel, low: "Soft", high: "Firm")
                LabeledSlider(title: "Tap stability", value: $settings.tapStability, low: "Off", high: "Strong")
            } header: {
                Text("Tip")
            } footer: {
                Text("Tip feel: how hard to press before it clicks (the mark on the pressure bar above). Tap stability: how far the pen can wobble during a click before it becomes a drag.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Scrolling") {
                Toggle("Only scroll while the pen touches the tablet", isOn: $settings.scrollOnlyWhileTouching)
                LabeledSlider(title: "Speed", value: $settings.scrollSpeed, low: "Slow", high: "Fast")
            }

            Section("Screen") {
                Picker("Map tablet to", selection: $settings.display) {
                    Text("Main display (with the menu bar)").tag("main")
                    ForEach(NSScreen.screens.map(\.localizedName), id: \.self) { Text($0).tag($0) }
                    Text("All displays").tag("all")
                }
                Toggle("Keep proportions (circles stay round)", isOn: $settings.keepProportions)
            }

            Section {
                Toggle("Pen enabled", isOn: $settings.penEnabled)
                Toggle("Open at login", isOn: $settings.openAtLogin)
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct PermissionRow: View {
    let title: String, pane: String

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Button("Open Settings") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
            }
        }
    }
}

private struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let low: String, high: String

    var body: some View {
        HStack {
            Text(title)
            Spacer(minLength: 24)
            Text(low).font(.caption).foregroundStyle(.secondary)
            Slider(value: $value, in: 0...1).frame(width: 220).labelsHidden()
            Text(high).font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct TabletPreview: View {
    @ObservedObject var settings: Settings
    @ObservedObject var live: LiveState

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                if !settings.keysOnRight { ExpressKeys() }
                surface
                if settings.keysOnRight { ExpressKeys() }
            }
            .animation(.easeInOut(duration: 0.2), value: settings.keysOnRight)

            PressureBar(pressure: live.pressure, threshold: settings.clickThreshold)

            HStack(spacing: 8) {
                Pill("Tip", active: live.tip && !live.eraser)
                Pill("Lower", active: live.lower)
                Pill("Upper", active: live.upper)
                Pill("Eraser", active: live.eraser)
            }
        }
        .padding(.vertical, 4)
    }

    private var surface: some View {
            GeometryReader { geo in
                let size = geo.size
                let area = settings.activeArea
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.15))
                    Rectangle()
                        .strokeBorder(Color.secondary.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .frame(width: size.width * area.width, height: size.height * area.height)
                        .offset(x: size.width * area.minX, y: size.height * area.minY)
                    if live.inProximity {
                        Circle()
                            .fill(live.tip ? Color.accentColor : Color.secondary)
                            .frame(width: live.tip ? 12 : 9, height: live.tip ? 12 : 9)
                            .position(x: live.position.x * size.width, y: live.position.y * size.height)
                    }
                }
            }
            .aspectRatio(Tablet.maxX / Tablet.maxY, contentMode: .fit)
    }
}

/// The tablet's column of 8 ExpressKeys around the Touch Ring.
private struct ExpressKeys: View {
    var body: some View {
        VStack(spacing: 4) {
            ForEach(0..<4, id: \.self) { _ in key }
            Circle()
                .strokeBorder(Color.secondary.opacity(0.4), lineWidth: 5)
                .frame(width: 30, height: 30)
                .padding(.vertical, 4)
            ForEach(0..<4, id: \.self) { _ in key }
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 8)
        .frame(maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.1)))
    }

    private var key: some View {
        RoundedRectangle(cornerRadius: 3).fill(Color.secondary.opacity(0.3)).frame(width: 30, height: 14)
    }
}

private struct PressureBar: View {
    let pressure: Double, threshold: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.15))
                Capsule().fill(Color.accentColor).frame(width: geo.size.width * pressure)
                Rectangle().fill(Color.primary.opacity(0.7))
                    .frame(width: 2, height: geo.size.height + 4)
                    .offset(x: geo.size.width * threshold - 1)
            }
        }
        .frame(height: 8)
    }
}

private struct Pill: View {
    let title: String, active: Bool
    init(_ title: String, active: Bool) { self.title = title; self.active = active }

    var body: some View {
        Text(title)
            .font(.caption)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(Capsule().fill(active ? Color.accentColor : Color.secondary.opacity(0.15)))
            .foregroundStyle(active ? Color.white : Color.secondary)
            .animation(.easeOut(duration: 0.1), value: active)
    }
}
