import SwiftUI

/// Wi-Fi, Bluetooth and sound output in the control center. The icon switches one on or off,
/// the rest of the row slides its list out of the hub's side, one at a time. The hub keeps its size.
struct Connections: View {
    var body: some View {
        let wifi = Wifi.shared, bluetooth = Bluetooth.shared, sound = Audio.output, theme = Theme.shared
        VStack(spacing: 2) {
            if wifi.present {
                row(.wifi, wifi.on ? "wifi" : "wifi.slash", "Wi-Fi", wifi.on ? wifi.name ?? "On" : "Off", on: wifi.on) { wifi.toggle() }
            }
            row(.bluetooth, "dot.radiowaves.left.and.right", "Bluetooth", subtitle(bluetooth), on: bluetooth.on, alert: bluetooth.warning != nil) { bluetooth.toggle() }
            row(.sound, sound.symbol, "Sound", sound.devices.first { $0.id == sound.current }?.name ?? "No output", on: !sound.muted) { sound.toggleMute() }
        }
        .padding(4).background(theme.raised.opacity(0.15), in: .rect(cornerRadius: Style.islandRadius))
        .task { // while it is on screen
            while !Task.isCancelled {
                bluetooth.refresh()
                await wifi.refresh()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private func subtitle(_ bluetooth: Bluetooth) -> String {
        if let name = bluetooth.warning { return "Click again: \(name) goes too" }
        guard bluetooth.on else { return "Off" }
        let connected = bluetooth.connected
        return connected.isEmpty ? "On" : connected.count == 1 ? connected[0].name : "\(connected.count) connected"
    }

    private func row(_ slide: HubSlides.Kind, _ symbol: String, _ name: String, _ text: String, on: Bool, alert: Bool = false, flip: @escaping () -> Void) -> some View {
        let theme = Theme.shared, open = HubSlides.shared.open == slide
        return HStack(spacing: 8) {
            Button(action: flip) {
                Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(on ? theme.bright : theme.dim)
                    .frame(width: 26, height: 26).background(theme.raised.opacity(on ? 0.4 : 0.15), in: .rect(cornerRadius: 7)).contentShape(.rect)
            }
            .buttonStyle(.plain).help("Turn \(name) \(on ? "off" : "on")").accessibilityLabel(name).accessibilityValue(on ? "On" : "Off")
            SlideButton(slide: slide) {
                HStack(spacing: 8) {
                    if !alert { Text(name).foregroundStyle(theme.bright).fixedSize() }
                    Spacer(minLength: 0)
                    Text(text).foregroundStyle(alert ? theme.yellow : theme.dim).lineLimit(1)
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(open ? theme.bright : theme.dim)
                }
                .font(Style.font(Style.body)).padding(.horizontal, 8).frame(height: Style.row)
            }
        }
        .padding(.leading, 2)
    }
}

/// The networks around, to join one
struct WifiList: View {
    let most: CGFloat

    var body: some View {
        let wifi = Wifi.shared, networks = Array(wifi.networks.prefix(12))
        SlideList(height: CGFloat(networks.count + 2) * Style.row, most: most, width: 260) {
            if !wifi.on {
                connectionNote("Wi-Fi is off")
            } else if !wifi.allowed {
                ConnectionItem(symbol: "location.fill", name: "Allow Location to see networks") { wifi.allow() }
            } else if networks.isEmpty {
                connectionNote(wifi.scanning ? "Looking for networks" : "No networks found")
            }
            ForEach(networks) { network in
                ConnectionItem(symbol: "wifi", name: network.id, value: network.level, checked: network.id == wifi.name, dim: !network.known,
                               busy: wifi.joining == network.id) { wifi.join(network) }
            }
            ConnectionItem(symbol: "gearshape.fill", name: "Wi-Fi settings", dim: true) { wifi.settings() }
        }
        .task(id: wifi.on) { if wifi.on { await wifi.scan() } }
    }
}

/// The paired devices, to connect one
struct BluetoothList: View {
    let most: CGFloat

    var body: some View {
        let bluetooth = Bluetooth.shared
        SlideList(height: CGFloat(max(bluetooth.devices.count, 1)) * Style.row, most: most, width: 260) {
            if bluetooth.devices.isEmpty { connectionNote(bluetooth.on ? "No paired devices" : "Bluetooth is off") }
            ForEach(bluetooth.devices) { device in
                ConnectionItem(symbol: device.symbol, name: device.name, checked: device.connected, dim: !device.connected,
                               busy: bluetooth.busy == device.id) { bluetooth.toggle(device) }
            }
        }
    }
}

/// The outputs, to choose one
struct SoundList: View {
    let most: CGFloat

    var body: some View {
        let sound = Audio.output
        SlideList(height: CGFloat(sound.devices.count) * Style.row, most: most, width: 260) {
            ForEach(sound.devices) { device in
                ConnectionItem(symbol: "speaker.fill", name: device.name, checked: device.id == sound.current) { sound.select(device) }
            }
        }
    }
}

/// A network, device or output in a list
struct ConnectionItem: View {
    let symbol, name: String
    var value: Double = 1
    var checked = false, dim = false, busy = false
    let action: () -> Void

    var body: some View {
        let theme = Theme.shared
        RowButton(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol, variableValue: value).font(.system(size: 11, weight: .medium)).frame(width: 16)
                Text(name).lineLimit(1)
                Spacer(minLength: 16)
                if busy { ProgressView().controlSize(.mini) } else if checked { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) }
            }
            .font(Style.font(Style.body)).foregroundStyle(checked ? theme.bright : dim ? theme.dim : theme.text)
        }
    }
}

@MainActor func connectionNote(_ text: String) -> some View {
    Text(text).font(Style.font(Style.body)).foregroundStyle(Theme.shared.dim)
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).frame(height: Style.row)
}
