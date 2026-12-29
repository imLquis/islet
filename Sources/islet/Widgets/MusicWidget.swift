import SwiftUI

/// The album cover, or a note while there is none
struct Cover: View {
    let size, radius: CGFloat
    var body: some View {
        let theme = Theme.shared
        Group {
            if let image = Music.shared.cover {
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "music.note").font(.system(size: size * 0.45)).foregroundStyle(theme.dim)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(theme.raised.opacity(0.4))
            }
        }
        .frame(width: size, height: size).clipShape(.rect(cornerRadius: radius))
    }
}

struct MusicWidget: View {
    let vertical: Bool
    var body: some View {
        let music = Music.shared, theme = Theme.shared
        if let song = music.song {
            if vertical {
                Cover(size: 22, radius: 6).opacity(music.playing ? 1 : 0.5)
            } else {
                HStack(spacing: 8) {
                    Cover(size: 18, radius: 4)
                    Text(song.artist.isEmpty ? song.title : "\(song.title) - \(song.artist)").lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(Style.font(Style.body)).foregroundStyle(music.playing ? theme.text : theme.dim)
                .frame(width: 230) // the same for every song
            }
        }
    }
}

struct MusicPanel: View {
    var body: some View {
        let music = Music.shared, theme = Theme.shared
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button { Panels.shared.close(); music.open() } label: { Cover(size: 72, radius: 8) }.buttonStyle(.plain)
                VStack(alignment: .leading, spacing: 3) {
                    Text(music.song?.title ?? "Nothing playing").font(Style.font(Style.title, .bold)).foregroundStyle(theme.bright)
                    Text(music.song?.artist ?? "").font(Style.font(Style.body)).foregroundStyle(theme.text)
                    Text(music.song?.album ?? "").font(Style.font(Style.small)).foregroundStyle(theme.dim)
                }
                .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            }
            if let length = music.song?.length, length > 0 {
                // Redrawn once a second, and only while this panel is open and music plays
                TimelineView(.animation(minimumInterval: 1, paused: !music.playing)) { time in
                    let position = music.position(at: time.date)
                    HStack(spacing: 8) {
                        Text(Self.time(position)).frame(width: 34, alignment: .leading)
                        ProgressLine(value: position / length) { music.seek(to: $0 * length) }
                        Text(Self.time(length)).frame(width: 34, alignment: .trailing)
                    }
                    .font(Style.font(10)).foregroundStyle(theme.dim)
                }
            }
            HStack(spacing: 14) {
                IconButton(symbol: "backward.fill") { music.back() }
                IconButton(symbol: music.playing ? "pause.fill" : "play.fill", size: 16) { music.toggle() }
                IconButton(symbol: "forward.fill") { music.next() }
            }
        }
        .padding(12)
        .frame(width: 290)
        .onAppear { music.askPosition() }
    }

    private static func time(_ seconds: Double) -> String { String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60) }
}

/// Click to go to that point of the song
private struct ProgressLine: View {
    let value: Double
    let seek: (Double) -> Void
    var body: some View {
        GeometryReader { box in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.shared.raised.opacity(0.5))
                Capsule().fill(Theme.shared.text).frame(width: box.size.width * min(max(value, 0), 1))
            }
            .frame(height: 3).frame(maxHeight: .infinity).contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onEnded { seek(min(max($0.location.x / box.size.width, 0), 1)) })
        }
        .frame(height: 14)
    }
}
