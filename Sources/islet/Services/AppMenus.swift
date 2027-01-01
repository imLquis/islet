import AppKit

/// One entry of an app's menu: a menu in its menu bar, an item, or a separator
struct MenuEntry: Identifiable, @unchecked Sendable { // AXUIElement is safe to use from any thread
    let id: Int // its place in its menu
    let title: String
    let enabled, submenu: Bool
    let mark: String // ✓, or nothing
    let shortcut: String // ⇧⌘W
    let element: AXUIElement
    var separator: Bool { title.isEmpty && !submenu }
}

/// A menu that slid out: the items of a menu in the list, or of an item's submenu
struct MenuLevel: Identifiable {
    let id: Int // how deep: 0 slid out of the panel, 1 out of that one
    let owner: MenuEntry
    let anchor: CGRect // its row, in the panel's window
    var items: [MenuEntry] = []
    var read = false
}

/// The menus of the app in front, read through Accessibility, as its menu bar would show them.
/// Only what is shown is read: the menus' names when the app panel opens, one menu's items when
/// it slides out. Nothing runs while the panel is closed. The app stays in front, as islet's
/// panels never take focus, so a chosen item does what it would do from the app's own menu bar.
@MainActor @Observable final class AppMenus {
    static let shared = AppMenus()
    private(set) var menus: [MenuEntry] = [] // the app's own first, without the Apple menu
    private(set) var levels: [MenuLevel] = [] // the menus that slid out, one out of the other
    @ObservationIgnored private var pid: pid_t = 0
    @ObservationIgnored private var asked = 0 // the latest question for the names; older answers are dropped
    @ObservationIgnored private var waiting: Task<Void, Never>?
    @ObservationIgnored private var pending: AXUIElement? // the row the mouse rests on, before its menu slides out
    private nonisolated static let queue = DispatchQueue(label: "islet.menus", qos: .userInitiated)

    /// The app panel opened: the names of the app's menus, none slid out
    func load() {
        waiting?.cancel()
        levels = []
        guard AXIsProcessTrusted(), let app = front() else { return clear() }
        if app.processIdentifier != pid { clear() } // else the names stay, and the panel keeps its size
        pid = app.processIdentifier
        asked += 1
        let number = asked, pid = pid
        Self.queue.async {
            let names = Self.menus(of: pid)
            DispatchQueue.main.async { MainActor.assumeIsolated { if AppMenus.shared.asked == number { AppMenus.shared.menus = names } } }
        }
    }

    /// The mouse came to a row, or left it: after a moment its submenu slides out, and those of the
    /// rows next to it go. The moment is longer while one is out, so that crossing other rows on
    /// the way to it changes nothing.
    func hover(_ item: MenuEntry, depth: Int, anchor: CGRect, inside: Bool) {
        guard inside else {
            if pending == item.element { waiting?.cancel(); pending = nil }
            return
        }
        waiting?.cancel()
        pending = item.element
        let opens = item.submenu && item.enabled
        if levels.count == depth + (opens ? 1 : 0), !opens || levels[depth].owner.element == item.element { return } // as it should be
        waiting = Task {
            try? await Task.sleep(for: .milliseconds(levels.count > depth ? 200 : 60))
            guard !Task.isCancelled else { return }
            pending = nil
            show(item, depth: depth, anchor: anchor)
        }
    }

    /// A click on a row: its submenu at once, or the item runs and the panel closes
    func pick(_ item: MenuEntry, depth: Int, anchor: CGRect) {
        guard item.enabled, !item.separator else { return }
        waiting?.cancel()
        if item.submenu { return show(item, depth: depth, anchor: anchor) }
        Panels.shared.close()
        levels = []
        Self.queue.async {
            // A command that opens a dialog may only answer once that is closed; it runs anyway
            AXUIElementSetMessagingTimeout(item.element, 0.5)
            AXUIElementPerformAction(item.element, kAXPressAction as CFString)
        }
    }

    /// Those deeper than the row go; its own submenu, if it has one, slides out
    private func show(_ item: MenuEntry, depth: Int, anchor: CGRect) {
        guard depth <= levels.count else { return }
        let opens = item.submenu && item.enabled
        if opens, levels.count > depth, levels[depth].owner.element == item.element {
            levels.removeSubrange((depth + 1)...)
            return
        }
        levels.removeSubrange(depth...)
        guard opens else { return }
        levels.append(MenuLevel(id: depth, owner: item, anchor: anchor))
        Self.queue.async {
            let items = Self.items(of: item.element)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let menus = AppMenus.shared
                    guard menus.levels.count > depth, menus.levels[depth].owner.element == item.element else { return }
                    menus.levels[depth].items = items
                    menus.levels[depth].read = true
                }
            }
        }
    }

    private func clear() {
        asked += 1
        pid = 0
        menus = []; levels = []
    }

    /// The app the panel is about. islet never comes to the front, so it is the frontmost one.
    private func front() -> NSRunningApplication? {
        let name = WindowManager.shared.frontApp, first = NSWorkspace.shared.frontmostApplication
        if first?.localizedName == name { return first }
        return NSWorkspace.shared.runningApplications.first { $0.activationPolicy == .regular && $0.localizedName == name }
    }

    // MARK: Accessibility

    private nonisolated static func get(_ element: AXUIElement, _ key: String) -> Any? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success ? value : nil
    }

    private nonisolated static func children(_ element: AXUIElement) -> [AXUIElement] {
        get(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    nonisolated static func menus(of pid: pid_t) -> [MenuEntry] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        guard let bar = get(app, kAXMenuBarAttribute).map({ $0 as! AXUIElement }) else { return [] }
        return children(bar).dropFirst().enumerated().compactMap { index, element in // the first is the Apple menu
            guard let title = get(element, kAXTitleAttribute) as? String, !title.isEmpty else { return nil }
            return MenuEntry(id: index, title: title, enabled: get(element, kAXEnabledAttribute) as? Bool ?? true, submenu: true,
                             mark: "", shortcut: "", element: element)
        }
    }

    /// The items of a menu in the menu bar, or of an item's submenu: both hold one AXMenu. Without
    /// the alternates, which the menu bar shows only while ⌥ is held.
    nonisolated static func items(of owner: AXUIElement) -> [MenuEntry] {
        AXUIElementSetMessagingTimeout(owner, 1)
        guard let menu = children(owner).first else { return [] }
        AXUIElementSetMessagingTimeout(menu, 1)
        var entries: [MenuEntry] = [], shown: (key: String, modifiers: Int)?
        for (index, element) in children(menu).enumerated() where get(element, kAXRoleAttribute) as? String == kAXMenuItemRole {
            let title = get(element, kAXTitleAttribute) as? String ?? "", submenu = !children(element).isEmpty
            if title.isEmpty && submenu { continue } // a view of its own, like Finder's tags
            let key = get(element, kAXMenuItemCmdCharAttribute) as? String ?? ""
            let modifiers = get(element, kAXMenuItemCmdModifiersAttribute) as? Int ?? 0
            if !title.isEmpty, let shown, alternate(key, modifiers, of: shown),
               get(element, kAXIdentifierAttribute) as? String != "itemSelected:" { continue } // Electron has none

            let entry = MenuEntry(id: index, title: title, enabled: get(element, kAXEnabledAttribute) as? Bool ?? false, submenu: submenu,
                                  mark: (get(element, kAXMenuItemMarkCharAttribute) as? String).map { $0.isEmpty ? "" : "✓" } ?? "",
                                  shortcut: shortcut(key, modifiers, glyph: get(element, kAXMenuItemCmdGlyphAttribute) as? Int), element: element)
            shown = entry.separator ? nil : (key, modifiers)
            if entry.separator, entries.last?.separator ?? true { continue } // none at the top, none twice
            entries.append(entry)
        }
        if entries.last?.separator == true { entries.removeLast() }
        return entries
    }

    /// An alternate has the key of the item above it, and adds ⌥ or ⌃ to its modifiers (as
    /// Close All ⌥⌘W under Close Window ⌘W, or Zoom All under Zoom). macOS tells no other way.
    /// Hide Others ⌥⌘H under Hide is the one that is always shown, and Electron apps have none.
    private nonisolated static func alternate(_ key: String, _ modifiers: Int, of above: (key: String, modifiers: Int)) -> Bool {
        let added = modifiers & ~above.modifiers
        guard key == above.key, modifiers != above.modifiers, added & ~6 == 0, above.modifiers & ~modifiers == 0 else { return false }
        if key.isEmpty { return above.modifiers & 8 != 0 } // both without a key, one marked so
        return key.uppercased() != "H"
    }

    /// As the menu bar writes it: 🌐⌃⌥⇧⌘ and the key
    private nonisolated static func shortcut(_ char: String, _ modifiers: Int, glyph: Int?) -> String {
        var key = char
        if let scalar = key.unicodeScalars.first, CharacterSet.controlCharacters.contains(scalar) || (0xE000 ... 0xF8FF).contains(scalar.value) {
            key = glyph.flatMap { glyphs[$0] } ?? functionKeys[scalar.value] ?? ""
        } else if key.isEmpty {
            key = glyph.flatMap { glyphs[$0] } ?? ""
        }
        guard !key.isEmpty else { return "" }
        var text = ""
        if modifiers & 16 != 0 { text += "🌐" }
        if modifiers & 4 != 0 { text += "⌃" }
        if modifiers & 2 != 0 { text += "⌥" }
        if modifiers & 1 != 0 { text += "⇧" }
        if modifiers & 8 == 0 { text += "⌘" }
        if key == "SS" { key = "ß" } // apps give it in capitals, which are two letters
        return text + (key == " " ? "Space" : key.count == 1 && key.uppercased().count == 1 ? key.uppercased() : key)
    }

    /// The keys AppKit writes as characters of its own, when the glyph is missing
    private nonisolated static let functionKeys: [UInt32: String] = [
        0xF700: "↑", 0xF701: "↓", 0xF702: "←", 0xF703: "→", 0xF728: "⌦", 0xF729: "↖", 0xF72B: "↘", 0xF72C: "⇞", 0xF72D: "⇟",
    ].merging((0 ..< 15).map { (UInt32(0xF704 + $0), "F\($0 + 1)") }) { a, _ in a }

    /// Keys without a letter, as the menu bar draws them (Carbon's kMenu…Glyph)
    private nonisolated static let glyphs: [Int: String] = [
        2: "⇥", 3: "⇤", 4: "⌅", 9: "Space", 10: "⌦", 11: "↩", 13: "↩", 23: "⌫", 27: "⎋", 28: "⌧",
        98: "⇞", 99: "⇪", 100: "←", 101: "→", 102: "↖", 104: "↑", 105: "↘", 106: "↓", 107: "⇟", 140: "⏏",
        111: "F1", 112: "F2", 113: "F3", 114: "F4", 115: "F5", 116: "F6", 117: "F7", 118: "F8", 119: "F9",
        120: "F10", 121: "F11", 122: "F12", 135: "F13", 136: "F14", 137: "F15",
    ]
}
