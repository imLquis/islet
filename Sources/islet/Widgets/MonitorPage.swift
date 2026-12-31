import SwiftUI

/// The hub's system monitor: the last minute of the processor, graphics, memory, power drawn and
/// network traffic, as small graphs. It measures only while it is open.
struct MonitorPage: View {
    let active: Bool // shown; else only laid out, and nothing is measured

    var body: some View {
        let samples = SystemMonitor.shared.samples, theme = Theme.shared
        let last = samples.last
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            Graph(symbol: "cpu", name: "CPU", value: last.map { percent($0.cpu) }, values: samples.map(\.cpu), top: 1)
            if samples.contains(where: { $0.gpu != nil }) || samples.isEmpty {
                Graph(symbol: "square.stack.3d.up", name: "GPU", value: last?.gpu.map(percent), values: samples.map { $0.gpu ?? 0 }, top: 1)
            }
            Graph(symbol: "memorychip", name: "Memory", value: last.map { percent($0.memory) }, values: samples.map(\.memory), top: 1)
            if samples.contains(where: { $0.watts != nil }) || samples.isEmpty {
                Graph(symbol: "bolt.fill", name: "Power", value: last?.watts.map { String(format: "%.1f W", $0) },
                      values: samples.map { $0.watts ?? 0 }, top: max(samples.compactMap(\.watts).max() ?? 0, 10), color: theme.yellow)
            }
            Graph(symbol: "arrow.down", name: "Download", value: last.map { speed($0.down) }, values: samples.map(\.down),
                  top: max(samples.map(\.down).max() ?? 0, 100_000))
            Graph(symbol: "arrow.up", name: "Upload", value: last.map { speed($0.up) }, values: samples.map(\.up),
                  top: max(samples.map(\.up).max() ?? 0, 100_000))
        }
        .task(id: active) { // measures while shown
            guard active else { return }
            SystemMonitor.shared.start()
            defer { SystemMonitor.shared.stop() }
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(3600)) }
        }
    }

    private func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }

    private func speed(_ bytes: Double) -> String {
        switch bytes {
        case ..<1_000: "\(Int(bytes)) B/s"
        case ..<1_000_000: "\(Int(bytes / 1_000)) KB/s"
        default: String(format: "%.1f MB/s", bytes / 1_000_000)
        }
    }
}

/// A name and the latest value over a line of the last minute
private struct Graph: View {
    let symbol, name: String
    let value: String?
    let values: [Double]
    let top: Double // the graph's height stands for this
    var color: Color? = nil

    var body: some View {
        let theme = Theme.shared, line = color ?? theme.bright
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 10, weight: .semibold)).frame(width: 14)
                Text(name).font(Style.font(Style.small))
                Spacer()
                Text(value ?? "–").font(Style.font(Style.small, .bold)).foregroundStyle(theme.bright).monospacedDigit()
                    .contentTransition(.numericText())
            }
            .foregroundStyle(theme.dim)
            ZStack {
                Spark(values: values, top: top, closed: true)
                    .fill(LinearGradient(colors: [line.opacity(0.25), line.opacity(0)], startPoint: .top, endPoint: .bottom))
                Spark(values: values, top: top).stroke(line, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
            .frame(height: 34)
            .animation(.linear(duration: 0.3), value: values.count)
        }
        .padding(10)
        .background(theme.raised.opacity(0.12), in: .rect(cornerRadius: Style.islandRadius))
    }
}

/// The values from left to right over a minute, the newest at the right edge
private struct Spark: Shape {
    let values: [Double]
    let top: Double
    var closed = false

    func path(in box: CGRect) -> Path {
        var p = Path()
        guard values.count > 1, top > 0 else { return p }
        let step = box.width / CGFloat(SystemMonitor.length - 1), start = box.width - step * CGFloat(values.count - 1)
        let points = values.enumerated().map { index, value in
            CGPoint(x: start + step * CGFloat(index), y: box.height * (1 - min(max(value / top, 0), 1)))
        }
        p.move(to: points[0])
        points.dropFirst().forEach { p.addLine(to: $0) }
        if closed {
            p.addLine(to: CGPoint(x: points.last!.x, y: box.height))
            p.addLine(to: CGPoint(x: points[0].x, y: box.height))
            p.closeSubpath()
        }
        return p
    }
}
