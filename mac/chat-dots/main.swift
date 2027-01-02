// Dots in the menu bar for each Claude chat that is busy on the server, and nothing when
// none is. The server side is modules/server/claude/chats.py.
import AppKit

let address = URL(string: ProcessInfo.processInfo.environment["CHAT_DOTS_URL"]
    ?? "https://server.taile21fb5.ts.net:3180/")!
let side: CGFloat = 18
let fade = 0.35             // seconds to grow in or shrink away
let orange = NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1)
let yellow = NSColor(srgbRed: 0.96, green: 0.74, blue: 0.16, alpha: 1)

struct Chat: Decodable {
    let id: String
    let doing: String
    let about: String
    let since: Double?      // milliseconds
    let url: String?
}

/// One chat's place in the menu bar.
@MainActor
final class Icon: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: side + 4)
    private var chat: Chat
    private var doing = Doing.thinking
    private var changed = Date()
    private let born = Date()
    private var leaving: Date?

    init(_ chat: Chat) {
        self.chat = chat
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        update(chat)
    }

    func update(_ chat: Chat) {
        self.chat = chat
        leaving = nil
        let now = Doing(rawValue: chat.doing) ?? .running
        if now != doing {
            doing = now
            changed = Date()
        }
        item.button?.toolTip = "\(doing.label): \(chat.about)"
        item.button?.setAccessibilityLabel("Claude chat, \(doing.label)")
    }

    func leave() {
        if leaving == nil { leaving = Date() }
    }

    /// Draws the next frame. False once it has shrunk away.
    func draw() -> Bool {
        var size = min(1, -born.timeIntervalSinceNow / fade)
        if let leaving {
            size = 1 + leaving.timeIntervalSinceNow / fade
            if size <= 0 { return false }
        }
        let shown = dots(doing, at: -changed.timeIntervalSinceNow)
        let colour = doing == .waiting ? yellow : orange
        item.button?.image = NSImage(size: NSSize(width: side, height: side), flipped: false) { _ in
            for dot in shown {
                let r = CGFloat(dot.radius * size) * side
                let x = CGFloat(0.5 + (dot.x - 0.5) * size) * side
                let y = CGFloat(0.5 + (dot.y - 0.5) * size) * side
                colour.withAlphaComponent(CGFloat(dot.alpha)).setFill()
                NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)).fill()
            }
            return true
        }
        return true
    }

    func remove() {
        NSStatusBar.system.removeStatusItem(item)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        var title = doing.label
        if let since = chat.since {
            let seconds = max(0, Int(Date().timeIntervalSince1970 - since / 1000))
            title += seconds < 60 ? ", \(seconds)s" : ", \(seconds / 60)m \(seconds % 60)s"
        }
        menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
        if !chat.about.isEmpty { menu.addItem(withTitle: chat.about, action: nil, keyEquivalent: "") }
        menu.addItem(.separator())
        if chat.url != nil {
            menu.addItem(withTitle: "Open chat", action: #selector(openChat), keyEquivalent: "").target = self
        }
        menu.addItem(withTitle: "Quit Chat Dots", action: #selector(quit), keyEquivalent: "").target = self
    }

    @objc private func openChat() {
        if let url = chat.url.flatMap({ URL(string: $0) }), url.host == "claude.ai" { NSWorkspace.shared.open(url) }
    }

    @objc private func quit() {
        NSApplication.shared.terminate(nil)
    }
}

@MainActor
final class Dots: NSObject, NSApplicationDelegate {
    private var icons: [String: Icon] = [:]
    private var animation: Timer?
    private var failures = 0
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        return URLSession(configuration: config)
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        ask()
    }

    /// Asks the server, then again a second after the answer, or ten if it cannot be reached.
    private func ask() {
        session.dataTask(with: address) { data, response, _ in
            let good = (response as? HTTPURLResponse)?.statusCode == 200
            let chats = good ? data.flatMap { try? JSONDecoder().decode([Chat].self, from: $0) } : nil
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.answered(chats) }
            }
        }.resume()
    }

    private func answered(_ chats: [Chat]?) {
        if let chats {
            failures = 0
            show(chats)
        } else {
            failures += 1
            if failures == 3 { show([]) }   // off Tailscale, or the server is down
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (failures < 3 ? 1 : 10)) {
            MainActor.assumeIsolated { self.ask() }
        }
    }

    private func show(_ chats: [Chat]) {
        for chat in chats {
            if let icon = icons[chat.id] { icon.update(chat) } else { icons[chat.id] = Icon(chat) }
        }
        let open = Set(chats.map { $0.id })
        for (id, icon) in icons where !open.contains(id) { icon.leave() }
        if !icons.isEmpty && animation == nil {
            let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { _ in
                MainActor.assumeIsolated { self.frame() }
            }
            RunLoop.main.add(timer, forMode: .common)   // keeps moving while a menu is open
            animation = timer
        }
    }

    private func frame() {
        for (id, icon) in icons where !icon.draw() {
            icon.remove()
            icons[id] = nil
        }
        if icons.isEmpty {
            animation?.invalidate()
            animation = nil
        }
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = Dots()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }    // the app itself does not keep it
}
