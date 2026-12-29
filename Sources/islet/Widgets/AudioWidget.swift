import SwiftUI

struct AudioWidget: View {
    let audio: Audio
    let vertical: Bool

    var body: some View {
        let theme = Theme.shared, input = audio === Audio.input
        HStack(spacing: 5) {
            Image(systemName: audio.symbol).font(.system(size: 12, weight: .medium)).frame(width: 18)
                .foregroundStyle(audio.muted ? (input ? theme.red : theme.dim) : theme.text)
            if !vertical, !input, let volume = audio.volume {
                Text("\(Int((volume * 100).rounded()))%").font(Style.font(Style.body)).foregroundStyle(theme.dim).fixedSize()
            }
        }
    }
}

struct AudioPanel: View {
    let audio: Audio

    var body: some View {
        let theme = Theme.shared, input = audio === Audio.input
        VStack(alignment: .leading, spacing: 0) {
            if input {
                RowButton { audio.toggleMute() } label: {
                    HStack(spacing: 10) {
                        Image(systemName: audio.symbol).font(.system(size: 13, weight: .medium)).frame(width: 20)
                            .foregroundStyle(audio.muted ? theme.red : theme.text)
                        Text(!audio.canMute ? "This mic can't be muted" : audio.muted ? "Turn mic on" : "Turn mic off")
                    }
                    .font(Style.font(Style.body)).foregroundStyle(audio.canMute ? theme.bright : theme.dim)
                }
                .disabled(!audio.canMute)
            }
            HStack(spacing: 10) {
                Button { audio.toggleMute() } label: {
                    Image(systemName: input ? "dial.medium" : audio.symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(theme.text)
                        .frame(width: 20, height: Style.row).contentShape(.rect)
                }
                .buttonStyle(.plain).disabled(input)
                if let volume = audio.volume {
                    ThinSlider(value: volume) { audio.set(volume: $0) }.opacity(audio.muted ? 0.4 : 1)
                    Text("\(Int((volume * 100).rounded()))%").font(Style.font(Style.body)).foregroundStyle(theme.text)
                        .frame(width: 38, alignment: .trailing)
                } else {
                    Text("This device sets its own level").font(Style.font(Style.small)).foregroundStyle(theme.dim)
                }
            }
            .padding(.horizontal, 8).padding(.bottom, 6)
            PanelHeading(input ? "Input" : "Output")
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
        if self === Audio.input { return muted ? "mic.slash.fill" : "mic.fill" }
        guard !muted, let volume else { return muted ? "speaker.slash.fill" : "speaker.wave.2.fill" }
        return volume == 0 ? "speaker.slash.fill" : volume < 0.3 ? "speaker.wave.1.fill" : volume < 0.6 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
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
