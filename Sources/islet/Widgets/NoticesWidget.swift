import SwiftUI

struct NoticesWidget: View {
    var body: some View {
        let unread = Notices.shared.unread > 0, theme = Theme.shared
        Image(systemName: "bell.fill").font(.system(size: 12, weight: .medium)).foregroundStyle(unread ? theme.bright : theme.text)
            .overlay(alignment: .topTrailing) { if unread { Circle().fill(theme.red).frame(width: 6, height: 6).offset(x: 3, y: -2) } }
            .frame(width: 18, height: 16)
    }
}

/// The latest notifications. A click opens the app, the cross takes one off this list.
struct NoticesPanel: View {
    private static let height: CGFloat = 56

    var body: some View {
        let notices = Notices.shared, theme = Theme.shared
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Notifications").font(Style.font(Style.title, .bold)).foregroundStyle(theme.bright)
                Spacer()
                if !notices.all.isEmpty {
                    Button { notices.clear() } label: {
                        Text("Clear").font(Style.font(Style.small)).foregroundStyle(theme.dim).frame(height: Style.row).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8).frame(height: Style.row)
            if !notices.allowed {
                RowButton { notices.allow() } label: { Text("Allow Accessibility to see them").font(Style.font(Style.body)).foregroundStyle(theme.text) }
            } else if notices.all.isEmpty {
                Text("Nothing new").font(Style.font(Style.body)).foregroundStyle(theme.dim).padding(.horizontal, 8).frame(height: Style.row)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) { ForEach(notices.all) { NoticeRow(notice: $0).frame(height: Self.height) } }
                }
                .scrollIndicators(.never)
                .frame(height: min(CGFloat(notices.all.count), 7.5) * Self.height)
            }
        }
        .padding(8)
        .frame(width: 340)
        .onAppear { notices.seen() }
    }
}

private struct NoticeRow: View {
    let notice: Notice
    @State private var hovering = false

    var body: some View {
        let theme = Theme.shared
        HStack(alignment: .top, spacing: 10) {
            Group {
                if let url = notice.url {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
                } else {
                    Image(systemName: "bell.fill").font(.system(size: 12)).foregroundStyle(theme.dim)
                }
            }
            .frame(width: 22, height: 22).padding(.top, 1).help(notice.app)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(notice.title.isEmpty ? notice.app : notice.title).font(Style.font(Style.body, .bold)).foregroundStyle(theme.bright)
                    Spacer(minLength: 0)
                    if hovering {
                        Button { Notices.shared.clear(notice) } label: {
                            Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(theme.text).frame(width: 18, height: 14).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text(age).font(Style.font(10)).foregroundStyle(theme.dim).fixedSize().frame(height: 14)
                    }
                }
                Text(notice.text.replacing("\n", with: " ")).font(Style.font(Style.small)).foregroundStyle(theme.text)
                    .lineLimit(2).multilineTextAlignment(.leading)
            }
            .lineLimit(1)
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(theme.raised.opacity(hovering ? 0.35 : 0), in: .rect(cornerRadius: 7))
        .contentShape(.rect)
        .onHover { hovering = $0 }
        .onTapGesture { Notices.shared.open(notice) }
    }

    private var age: String {
        let minutes = Int(max(Clock.shared.now.timeIntervalSince(notice.date), 0) / 60)
        return minutes < 1 ? "now" : minutes < 60 ? "\(minutes)m" : minutes < 1440 ? "\(minutes / 60)h" : "\(minutes / 1440)d"
    }
}
