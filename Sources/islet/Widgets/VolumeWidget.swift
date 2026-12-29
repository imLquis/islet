import SwiftUI

struct VolumeWidget: View {
    let vertical: Bool

    var body: some View {
        let audio = Audio.shared, theme = Theme.shared
        HStack(spacing: 6) {
            Image(systemName: audio.symbol).font(.system(size: 12, weight: .medium)).frame(width: 18)
                .foregroundStyle(audio.muted ? theme.dim : theme.text)
            if !vertical, let volume = audio.volume {
                Text("\(Int((volume * 100).rounded()))%").font(Style.font(Style.body)).foregroundStyle(theme.dim).fixedSize()
            }
        }
    }
}

struct VolumePanel: View {
    var body: some View {
        let audio = Audio.shared, theme = Theme.shared
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button { audio.toggleMute() } label: {
                    Image(systemName: audio.symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(theme.text)
                        .frame(width: 20, height: Style.row).contentShape(.rect)
                }
                .buttonStyle(.plain)
                if let volume = audio.volume {
                    ThinSlider(value: volume) { audio.set(volume: $0) }.opacity(audio.muted ? 0.4 : 1)
                    Text("\(Int((volume * 100).rounded()))%").font(Style.font(Style.body)).foregroundStyle(theme.text)
                        .frame(width: 38, alignment: .trailing)
                } else {
                    Text("This device sets its own volume").font(Style.font(Style.small)).foregroundStyle(theme.dim)
                }
            }
            .padding(.horizontal, 8).padding(.bottom, 6)
            Text("Output").font(Style.font(Style.small)).foregroundStyle(theme.dim).padding(.horizontal, 8).frame(height: 24)
            ForEach(audio.devices) { device in
                let current = device.id == audio.current
                RowButton { audio.select(device) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).opacity(current ? 1 : 0).frame(width: 20)
                        Text(device.name).lineLimit(1)
                    }
                    .font(Style.font(Style.body)).foregroundStyle(current ? theme.bright : theme.text)
                }
            }
        }
        .padding(8)
        .frame(width: 270)
    }
}

extension Audio {
    var symbol: String {
        guard !muted, let volume, volume > 0 else { return muted || volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill" }
        return volume < 0.3 ? "speaker.wave.1.fill" : volume < 0.6 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
    }
}

struct ThinSlider: View {
    let value: Double
    let change: (Double) -> Void

    var body: some View {
        GeometryReader { box in
            let knob: CGFloat = 12, room = box.size.width - knob
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.shared.raised.opacity(0.5)).frame(height: 4)
                Capsule().fill(Theme.shared.text).frame(width: knob / 2 + room * value, height: 4)
                Circle().fill(Theme.shared.bright).frame(width: knob, height: knob).offset(x: room * value)
            }
            .frame(maxHeight: .infinity).contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { change(($0.location.x - knob / 2) / room) })
        }
        .frame(height: Style.row)
    }
}
