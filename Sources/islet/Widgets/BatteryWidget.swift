import SwiftUI

struct BatteryWidget: View {
    let vertical: Bool
    var body: some View {
        let battery = Battery.shared, theme = Theme.shared, percent = battery.percent ?? 0
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 6))
        layout {
            Image(systemName: battery.symbol).font(.system(size: vertical ? 12 : 14))
                .foregroundStyle(battery.lowPower ? theme.yellow : percent <= 20 && !battery.plugged ? theme.red : theme.text)
            Text(vertical ? "\(percent)" : "\(percent)%").font(Style.font(vertical ? 9.5 : Style.body)).foregroundStyle(theme.dim)
        }
        .fixedSize()
    }
}

extension Battery {
    var symbol: String {
        guard let percent else { return "battery.0percent" }
        if plugged { return "battery.100percent.bolt" }
        return "battery.\(percent > 87 ? 100 : percent > 62 ? 75 : percent > 37 ? 50 : percent > 10 ? 25 : 0)percent"
    }
}

struct BatteryPanel: View {
    var body: some View {
        let battery = Battery.shared, theme = Theme.shared
        VStack(spacing: 10) {
            HStack {
                Text("\(battery.percent ?? 0)%").font(Style.font(Style.title, .bold)).foregroundStyle(theme.bright)
                Spacer(minLength: 24)
                Text(status(battery)).font(Style.font(Style.small)).foregroundStyle(theme.dim)
            }
            .padding(.horizontal, 2)
            HStack(spacing: 6) {
                mode("leaf.fill", "Low Power Mode", on: battery.lowPower, tint: theme.yellow) { battery.set(lowPower: true) }
                mode("bolt.fill", "Normal power", on: !battery.lowPower, tint: theme.bright) { battery.set(lowPower: false) }
            }
        }
        .padding(12)
        .frame(width: 190)
    }

    private func status(_ battery: Battery) -> String {
        let time = battery.minutes.map { "\($0 / 60):" + String(format: "%02d", $0 % 60) }
        if battery.charging { return time.map { "full in \($0)" } ?? "charging" }
        return battery.plugged ? "plugged in" : time.map { "\($0) left" } ?? "on battery"
    }

    private func mode(_ symbol: String, _ help: String, on: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button { Panels.shared.close(); action() } label: {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(on ? tint : Theme.shared.dim)
                .frame(maxWidth: .infinity).frame(height: 32)
                .background(Theme.shared.raised.opacity(on ? 0.6 : 0.15), in: .rect(cornerRadius: 8))
                .contentShape(.rect)
        }
        .buttonStyle(.plain).help(help).accessibilityLabel(help)
    }
}
