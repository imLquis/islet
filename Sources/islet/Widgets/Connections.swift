import SwiftUI

/// Wi-Fi, Bluetooth and sound output in the control center. The icon switches one on or off,
/// the rest of the row unfolds its list, one at a time.
struct Connections: View {
    private enum Part { case wifi, bluetooth, sound }
    @State private var open: Part?

    var body: some View {
        let wifi = Wifi.shared, bluetooth = Bluetooth.shared, sound = Audio.output, theme = Theme.shared
        VStack(spacing: 2) {
            if wifi.present {
                row(.wifi, wifi.on ? "wifi" : "wifi.slash", "Wi-Fi", wifi.on ? wifi.name ?? "On" : "Off", on: wifi.on) { wifi.toggle() }
                if open == .wifi {
                    if !wifi.on {
                        note("Wi-Fi is off")
                    } else if !wifi.allowed {
                        item("location.fill", "Allow Location to see networks") { wifi.allow() }
                    } else if wifi.networks.isEmpty {
                        note(wifi.scanning ? "Looking for networks" : "No networks found")
                    }
                    ForEach(wifi.networks.prefix(6)) { network in
                        item("wifi", network.id, value: network.level, checked: network.id == wifi.name, dim: !network.known, busy: wifi.joining == network.id) { wifi.join(network) }
                    }
                    item("gearshape.fill", "Wi-Fi settings", dim: true) { wifi.settings() }
                }
            }
            row(.bluetooth, "dot.radiowaves.left.and.right", "Bluetooth", subtitle(bluetooth), on: bluetooth.on, alert: bluetooth.warning != nil) { bluetooth.toggle() }
            if open == .bluetooth {
                if bluetooth.devices.isEmpty { note(bluetooth.on ? "No paired devices" : "Bluetooth is off") }
                ForEach(bluetooth.devices.prefix(8)) { device in
                    item(device.symbol, device.name, checked: device.connected, dim: !device.connected, busy: bluetooth.busy == device.id) { bluetooth.toggle(device) }
                }
            }
            row(.sound, sound.symbol, "Sound", sound.devices.first { $0.id == sound.current }?.name ?? "No output", on: !sound.muted) { sound.toggleMute() }
            if open == .sound {
                ForEach(sound.devices) { device in
                    item("speaker.fill", device.name, checked: device.id == sound.current) { sound.select(device) }
                }
            }
        }
        .padding(4).background(theme.raised.opacity(0.15), in: .rect(cornerRadius: Style.islandRadius))
        .task { // while it is on screen
            while !Task.isCancelled {
                bluetooth.refresh()
                await wifi.refresh()
                try? await Task.sleep(for: .seconds(3))
            }
        }
        .task(id: open == .wifi && wifi.on) { if open == .wifi { await wifi.scan() } }
    }

    private func subtitle(_ bluetooth: Bluetooth) -> String {
        if let name = bluetooth.warning { return "Click again: \(name) goes too" }
        guard bluetooth.on else { return "Off" }
        let connected = bluetooth.connected
        return connected.isEmpty ? "On" : connected.count == 1 ? connected[0].name : "\(connected.count) connected"
    }

    private func row(_ part: Part, _ symbol: String, _ name: String, _ text: String, on: Bool, alert: Bool = false, flip: @escaping () -> Void) -> some View {
        let theme = Theme.shared
        return HStack(spacing: 8) {
            Button(action: flip) {
                Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(on ? theme.bright : theme.dim)
                    .frame(width: 30, height: 30).background(theme.raised.opacity(on ? 0.6 : 0.15), in: .rect(cornerRadius: 8)).contentShape(.rect)
            }
            .buttonStyle(.plain).help("Turn \(name) \(on ? "off" : "on")").accessibilityLabel(name).accessibilityValue(on ? "On" : "Off")
            Button { open = open == part ? nil : part } label: {
                HStack(spacing: 8) {
                    if !alert { Text(name).foregroundStyle(theme.bright).fixedSize() }
                    Spacer(minLength: 0)
                    Text(text).foregroundStyle(alert ? theme.yellow : theme.dim).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(theme.dim)
                        .rotationEffect(.degrees(open == part ? 180 : 0))
                }
                .font(Style.font(Style.body)).padding(.trailing, 8).frame(height: 34).contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 2)
    }

    private func item(_ symbol: String, _ name: String, value: Double = 1, checked: Bool = false, dim: Bool = false, busy: Bool = false, action: @escaping () -> Void) -> some View {
        let theme = Theme.shared
        return RowButton(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol, variableValue: value).font(.system(size: 11, weight: .medium)).frame(width: 16)
                Text(name).lineLimit(1)
                Spacer(minLength: 0)
                if busy { ProgressView().controlSize(.mini) } else if checked { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) }
            }
            .font(Style.font(Style.body)).foregroundStyle(checked ? theme.bright : dim ? theme.dim : theme.text)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(Style.font(Style.body)).foregroundStyle(Theme.shared.dim)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).frame(height: Style.row)
    }
}
