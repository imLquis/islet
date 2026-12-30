import AppKit

struct Notice: Identifiable, Equatable {
    let id, app, title, text: String
    let date: Date
    let url: URL? // of the app
}

/// Collects notifications as macOS shows them. There is no official way to read those of other
/// apps, so this reads Notification Center's windows, which needs Accessibility access. macOS
/// says when something changes there, so nothing runs in between. They are kept in memory only.
/// Opening Notification Center brings in the ones it still has.
@MainActor @Observable final class Notices {
    static let shared = Notices()
    private(set) var all: [Notice] = [] // newest first
    private(set) var unread = 0
    private(set) var allowed = false
    @ObservationIgnored private var observer: AXObserver?
    @ObservationIgnored private var exit: DispatchSourceProcess?
    @ObservationIgnored private var reading = false
    @ObservationIgnored private var again = false
    @ObservationIgnored private var cleared: [String] = []
    private nonisolated static let queue = DispatchQueue(label: "islet.notices", qos: .utility)
    private nonisolated static let center = "com.apple.notificationcenterui"

    func start() {
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main) { _ in
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(500))
                Notices.shared.attach()
            }
        }
        attach()
    }

    private func attach() {
        allowed = AXIsProcessTrusted()
        if !allowed { observer = nil; exit = nil }
        guard allowed, observer == nil else { return }
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: Self.center).first?.processIdentifier,
              AXObserverCreate(pid, { _, _, _, _ in MainActor.assumeIsolated { Notices.shared.changed() } }, &observer) == .success, let observer
        else { return retry() }
        let app = AXUIElementCreateApplication(pid)
        for name in [kAXWindowCreatedNotification, kAXLayoutChangedNotification] { AXObserverAddNotification(observer, app, name as CFString, nil) }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        // macOS starts it anew now and then
        let exit = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
        exit.setEventHandler { MainActor.assumeIsolated { Notices.shared.observer = nil; Notices.shared.exit = nil; Notices.shared.retry() } }
        exit.activate()
        self.exit = exit
    }

    private func retry() {
        Task { try? await Task.sleep(for: .seconds(5)); attach() }
    }

    /// Many changes come while a banner slides in: read once it has settled, and at most once
    /// a second
    private func changed() {
        if reading { again = true; return }
        reading = true
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            again = false
            let found = await withCheckedContinuation { done in Self.queue.async { done.resume(returning: Self.read()) } }
            add(found)
            try? await Task.sleep(for: .milliseconds(600))
            reading = false
            if again { changed() }
        }
    }

    private func add(_ found: [Notice]) {
        let new = found.filter { notice in
            !cleared.contains(notice.id) && !all.contains { old in
                old.id == notice.id || old.app == notice.app && old.title == notice.title && old.text == notice.text && abs(old.date.timeIntervalSince(notice.date)) < 120
            }
        }
        guard !new.isEmpty else { return }
        all = Array((new + all).sorted { $0.date > $1.date }.prefix(50))
        let fresh = new.filter { $0.date.timeIntervalSinceNow > -60 }
        if Panels.shared.open != .notices {
            unread += fresh.count
            if let newest = fresh.max(by: { $0.date < $1.date }) { NotchIsland.shared.flash(.notice(newest)) }
        }
    }

    func seen() { if unread != 0 { unread = 0 } }

    /// Only here, not in Notification Center
    func clear(_ notice: Notice? = nil) {
        cleared = Array((cleared + (notice.map { [$0.id] } ?? all.map(\.id))).suffix(200))
        if let notice { all.removeAll { $0.id == notice.id } } else { all = [] }
        seen()
    }

    func open(_ notice: Notice) {
        Panels.shared.close()
        if let url = notice.url { NSWorkspace.shared.openApplication(at: url, configuration: .init()) }
        clear(notice)
    }

    func allow() {
        Panels.shared.close()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    // MARK: Notification Center's windows

    private nonisolated static func get(_ element: AXUIElement, _ key: String) -> Any? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success ? value : nil
    }

    private nonisolated static func read() -> [Notice] {
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: center).first?.processIdentifier else { return [] }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        var found: [Notice] = []
        func look(_ element: AXUIElement, _ depth: Int) {
            guard depth < 10 else { return }
            if (get(element, kAXSubroleAttribute) as? String)?.hasPrefix("AXNotificationCenter") == true {
                if let notice = notice(element) { found.append(notice) }
                return
            }
            guard get(element, kAXRoleAttribute) as? String != "AXOpaqueProviderGroup" else { return } // the widgets
            for child in get(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] { look(child, depth + 1) }
        }
        for window in get(app, kAXWindowsAttribute) as? [AXUIElement] ?? [] { look(window, 0) }
        return found
    }

    private nonisolated static func notice(_ element: AXUIElement) -> Notice? {
        var texts: [String: String] = [:]
        for child in get(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] where get(child, kAXRoleAttribute) as? String == kAXStaticTextRole {
            texts[get(child, "AXIdentifier") as? String ?? "age"] = get(child, kAXValueAttribute) as? String
        }
        let title = texts["title"] ?? "", summary = get(element, kAXDescriptionAttribute) as? String ?? ""
        let text = [texts["subtitle"], texts["body"]].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
        guard !title.isEmpty || !text.isEmpty else { return nil }
        // "App, title, text"
        let app = summary.range(of: ", " + title).map { String(summary[..<$0.lowerBound]) } ?? ""
        return Notice(id: get(element, "AXIdentifier") as? String ?? "\(app)\(title)\(text)", app: app, title: title, text: text,
                      date: date(texts["age"]), url: url(app))
    }

    /// From "5m ago" or "2 days ago". A banner that just came says nothing, or "now".
    nonisolated static func date(_ age: String?) -> Date {
        guard let age, !age.isEmpty else { return Date() }
        if age.lowercased().hasPrefix("yesterday") { return Date(timeIntervalSinceNow: -86400) }
        guard let match = age.firstMatch(of: /(\d+)\s*([a-zA-Z])/), let number = Double(match.1) else { return Date() }
        let unit: Double = switch match.2.lowercased() { case "s": 1; case "m": 60; case "h": 3600; case "d": 86400; case "w": 604800; default: 0 }
        return Date(timeIntervalSinceNow: -number * unit)
    }

    private nonisolated static func url(_ app: String) -> URL? {
        guard !app.isEmpty else { return nil }
        if let running = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == app })?.bundleURL { return running }
        return ["/Applications", "/System/Applications", "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]
            .map { URL(fileURLWithPath: "\($0)/\(app).app") }.first { FileManager.default.fileExists(atPath: $0.path) }
    }
}
