import SwiftUI

/// A switch in the control center
struct ControlSwitch: Identifiable {
    let symbol, name: String
    let on: Bool
    var enabled = true
    let flip: () -> Void
    var id: String { name }
}

/// Control center, a page of the hub: connections, switches, levels, and the choice of layout and
/// side. As tall as the hub's pages: six switches, in two rows; with more, the sixth slides the
/// rest out.
struct ControlsPanel: View {
    static let shown = 6

    var body: some View {
        let sound = Audio.output, brightness = Brightness.shared, toggles = Self.toggles()
        VStack(spacing: Hub.gap) {
            Connections()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach(toggles.count > Self.shown ? Array(toggles.prefix(Self.shown - 1)) : toggles) { ToggleTile(toggle: $0) }
                if toggles.count > Self.shown { MoreTile(count: toggles.count - Self.shown + 1) }
            }
            HStack(spacing: 16) {
                if let volume = sound.volume {
                    LevelRow(symbol: sound.symbol, value: volume, dimmed: sound.muted) { sound.toggleMute() } change: { sound.set(volume: $0) }
                }
                if let level = brightness.level {
                    LevelRow(symbol: "sun.max.fill", value: level) { brightness.set($0) }
                }
            }
            HStack(spacing: 8) {
                choice(LayoutKind.allCases, Settings.shared.config.layout) { Text($0.rawValue.capitalized) } pick: { Settings.shared.set(layout: $0) }
                if let bar = Panels.shared.bar {
                    choice(Side.allCases, bar.side) { side in
                        Image(systemName: "rectangle.\(side.rawValue)half.inset.filled").font(.system(size: 13))
                            .accessibilityLabel("Bar: \(side.rawValue)").help("Bar: \(side.rawValue)")
                    } pick: { Settings.shared.set(side: $0, on: bar.screen) }
                    .frame(width: 160)
                }
            }
        }
        .task { await Switches.shared.refresh() }
    }

    /// Built in first, then your own from config.json
    @MainActor static func toggles() -> [ControlSwitch] {
        let switches = Switches.shared, battery = Battery.shared, mic = Audio.input
        var all = [
            ControlSwitch(symbol: switches.dark ? "moon.fill" : "sun.max.fill", name: "Dark mode", on: switches.dark) { switches.toggleDark() },
            ControlSwitch(symbol: mic.symbol, name: "Mic", on: !mic.muted, enabled: mic.canMute) { mic.toggleMute() },
            ControlSwitch(symbol: "cup.and.saucer.fill", name: "Keep awake", on: switches.awake) { switches.toggleAwake() },
        ]
        if battery.percent != nil {
            all.append(ControlSwitch(symbol: "leaf.fill", name: "Low Power", on: battery.lowPower) { battery.set(lowPower: !battery.lowPower) })
        }
        for item in Settings.shared.config.switches {
            all.append(ControlSwitch(symbol: item.symbol, name: item.name, on: switches.on.contains(item.name)) { switches.flip(item) })
        }
        return all
    }

    private func choice<Value: Hashable>(_ all: [Value], _ current: Value, @ViewBuilder label: @escaping (Value) -> some View, pick: @escaping (Value) -> Void) -> some View {
        HStack(spacing: 2) {
            ForEach(all, id: \.self) { value in
                Button { pick(value) } label: {
                    label(value).font(Style.font(Style.small)).foregroundStyle(value == current ? Theme.shared.bright : Theme.shared.dim)
                        .frame(maxWidth: .infinity).frame(height: 26)
                        .background(Theme.shared.raised.opacity(value == current ? 0.4 : 0), in: .rect(cornerRadius: 8))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2).background(Theme.shared.raised.opacity(0.15), in: .rect(cornerRadius: Style.islandRadius))
    }

}

/// A switch: its icon and name side by side, filled while on
private struct ToggleTile: View {
    let toggle: ControlSwitch
    @State private var hovering = false

    var body: some View {
        let theme = Theme.shared, on = toggle.on
        Button(action: toggle.flip) {
            HStack(spacing: 8) {
                Image(systemName: toggle.symbol).font(.system(size: 12, weight: .semibold)).frame(width: 16)
                Text(toggle.name).font(Style.font(Style.small)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(on ? theme.bright : theme.dim)
            .padding(.horizontal, 10).frame(height: 32)
            .background(theme.raised.opacity(on ? 0.4 : hovering ? 0.25 : 0.15), in: .rect(cornerRadius: Style.islandRadius))
            .contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(!toggle.enabled).accessibilityValue(on ? "On" : "Off")
        .onHover { hovering = $0 }
    }
}

/// In the sixth place when there are more switches: slides the rest out
private struct MoreTile: View {
    let count: Int

    var body: some View {
        let theme = Theme.shared
        SlideButton(slide: .switches) {
            HStack(spacing: 8) {
                Image(systemName: "ellipsis").font(.system(size: 12, weight: .semibold)).frame(width: 16)
                Text("\(count) more").font(Style.font(Style.small))
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
            }
            .foregroundStyle(theme.dim)
            .padding(.horizontal, 10).frame(height: 32)
            .background(theme.raised.opacity(0.15), in: .rect(cornerRadius: Style.islandRadius))
        }
    }
}

/// The switches past the sixth, as rows
struct MoreSwitches: View {
    let most: CGFloat

    var body: some View {
        let rest = Array(ControlsPanel.toggles().dropFirst(ControlsPanel.shown - 1)), theme = Theme.shared
        SlideList(height: CGFloat(rest.count) * Style.row, most: most) {
            ForEach(rest) { toggle in
                RowButton(action: toggle.flip) {
                    HStack(spacing: 10) {
                        Image(systemName: toggle.symbol).font(.system(size: 11, weight: .semibold)).frame(width: 16)
                        Text(toggle.name).lineLimit(1)
                        Spacer(minLength: 16)
                        if toggle.on { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) }
                    }
                    .font(Style.font(Style.body)).foregroundStyle(toggle.on ? theme.bright : theme.dim)
                }
                .disabled(!toggle.enabled)
            }
        }
    }
}

/// Icon, slider, percentage
struct LevelRow: View {
    let symbol: String
    let value: Double
    var dimmed = false
    var press: (() -> Void)?
    let change: (Double) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button { press?() } label: {
                Image(systemName: symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.shared.text)
                    .frame(width: 20, height: Style.row).contentShape(.rect)
            }
            .buttonStyle(.plain).allowsHitTesting(press != nil)
            ThinSlider(value: value, change: change).opacity(dimmed ? 0.4 : 1)
            Text("\(Int((value * 100).rounded()))%").font(Style.font(Style.body)).foregroundStyle(Theme.shared.text)
                .frame(width: 36, alignment: .trailing)
        }
        .padding(.horizontal, 4)
        .frame(height: Style.row)
    }
}
