import SwiftUI

/// Control center, a page of the hub: connections, switches, levels, and the choice of layout and side
struct ControlsPanel: View {
    var body: some View {
        let switches = Switches.shared, battery = Battery.shared, mic = Audio.input, sound = Audio.output, brightness = Brightness.shared
        VStack(spacing: 8) {
            Connections()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                tile(switches.dark ? "moon.fill" : "sun.max.fill", "Dark mode", switches.dark) { switches.toggleDark() }
                tile(mic.symbol, "Mic", !mic.muted) { mic.toggleMute() }.disabled(!mic.canMute)
                tile("cup.and.saucer.fill", "Keep awake", switches.awake) { switches.toggleAwake() }
                if battery.percent != nil {
                    tile("leaf.fill", "Low Power", battery.lowPower) { battery.set(lowPower: !battery.lowPower) }
                }
                ForEach(Settings.shared.config.switches) { item in
                    tile(item.symbol, item.name, switches.on.contains(item.name)) { switches.flip(item) }
                }
            }
            VStack(spacing: 0) {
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
        .task { await switches.refresh() }
    }

    private func choice<Value: Hashable>(_ all: [Value], _ current: Value, @ViewBuilder label: @escaping (Value) -> some View, pick: @escaping (Value) -> Void) -> some View {
        HStack(spacing: 2) {
            ForEach(all, id: \.self) { value in
                Button { pick(value) } label: {
                    label(value).font(Style.font(Style.small)).foregroundStyle(value == current ? Theme.shared.bright : Theme.shared.dim)
                        .frame(maxWidth: .infinity).frame(height: 26)
                        .background(Theme.shared.raised.opacity(value == current ? 0.6 : 0), in: .rect(cornerRadius: 7))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2).background(Theme.shared.raised.opacity(0.15), in: .rect(cornerRadius: 9))
    }

    private func tile(_ symbol: String, _ name: String, _ on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).frame(height: 16)
                Text(name).font(Style.font(10.5)).lineLimit(1)
            }
            .foregroundStyle(on ? Theme.shared.bright : Theme.shared.dim)
            .frame(maxWidth: .infinity).frame(height: 54)
            .background(Theme.shared.raised.opacity(on ? 0.6 : 0.15), in: .rect(cornerRadius: Style.islandRadius))
            .contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityValue(on ? "On" : "Off")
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
        HStack(spacing: 10) {
            Button { press?() } label: {
                Image(systemName: symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.shared.text)
                    .frame(width: 20, height: Style.row).contentShape(.rect)
            }
            .buttonStyle(.plain).allowsHitTesting(press != nil)
            ThinSlider(value: value, change: change).opacity(dimmed ? 0.4 : 1)
            Text("\(Int((value * 100).rounded()))%").font(Style.font(Style.body)).foregroundStyle(Theme.shared.text)
                .frame(width: 38, alignment: .trailing)
        }
        .padding(.horizontal, 8)
    }
}
