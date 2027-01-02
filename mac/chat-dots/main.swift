// Dots in the menu bar for each Claude chat that is busy on the server, and nothing when
// none is. The server side is modules/server/claude/chats.py.
import AppKit

let address = URL(string: ProcessInfo.processInfo.environment["CHAT_DOTS_URL"]
    ?? "https://server.taile21fb5.ts.net:3180/")!
let side: CGFloat = 22
let framesPerSecond = 60.0
let yellow = NSColor(srgbRed: 0.96, green: 0.74, blue: 0.16, alpha: 1)

struct Chat: Decodable {
    let id: String
    let doing: String
    let about: String
    let since: Double?      // milliseconds
    let url: String?
}

/// The soft knock when a chat finishes its turn or needs him. Off and on from any icon's menu.
@MainActor
enum Knock {
    private static let sound = Bundle.main.url(forResource: "knock", withExtension: "mp3")
        .flatMap { NSSound(contentsOf: $0, byReference: false) }

    static var on: Bool {
        get { !UserDefaults.standard.bool(forKey: "silent") }
        set { UserDefaults.standard.set(!newValue, forKey: "silent") }
    }

    static func play() {
        guard on else { return }
        sound?.stop()       // it does not start again while still playing
        sound?.play()
    }
}

/// One chat's place in the menu bar.
@MainActor
final class Icon: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: side + 2)
    private var chat: Chat
    private(set) var doing: Doing       // what it is doing; the dots can be a moment behind
    private(set) var isLeaving = false
    private var player: Player
    private var drawn = Date()

    init(_ chat: Chat) {
        self.chat = chat
        doing = Doing(rawValue: chat.doing) ?? .running
        player = Player(doing)
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        update(chat)
    }

    func update(_ chat: Chat) {
        self.chat = chat
        isLeaving = false
        doing = Doing(rawValue: chat.doing) ?? .running
        player.show(doing)
        item.button?.toolTip = "\(doing.label): \(chat.about)"
        item.button?.setAccessibilityLabel("Claude chat, \(doing.label)")
    }

    func leave() {
        isLeaving = true
        player.leave()
    }

    /// Draws the next frame. False once it has left.
    func draw() -> Bool {
        let now = Date()
        guard let dots = player.advance(min(0.1, now.timeIntervalSince(drawn))) else { return false }
        drawn = now
        let yellowNow = player.doing == .waiting
        // A template image is coloured by the menu bar, like the other icons. Yellow stays yellow.
        let colour = yellowNow ? yellow : .black
        let image = NSImage(size: NSSize(width: side, height: side), flipped: true) { _ in
            let unit = side / 48
            for dot in dots {
                colour.withAlphaComponent(CGFloat(dot.alpha)).setFill()
                NSBezierPath(ovalIn: NSRect(x: CGFloat(dot.x - dot.width) * unit, y: CGFloat(dot.y - dot.height) * unit,
                                            width: CGFloat(2 * dot.width) * unit, height: CGFloat(2 * dot.height) * unit)).fill()
            }
            return true
        }
        image.isTemplate = !yellowNow
        item.button?.image = image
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
        let sound = menu.addItem(withTitle: "Sound", action: #selector(switchSound), keyEquivalent: "")
        sound.target = self
        sound.state = Knock.on ? .on : .off
        menu.addItem(withTitle: "Quit Chat Dots", action: #selector(quit), keyEquivalent: "").target = self
    }

    @objc private func openChat() {
        if let url = chat.url.flatMap({ URL(string: $0) }), url.host == "claude.ai" { NSWorkspace.shared.open(url) }
    }

    @objc private func switchSound() {
        Knock.on.toggle()
        Knock.play()
    }

    @objc private func quit() {
        NSApplication.shared.terminate(nil)
    }
}

@MainActor
final class Dots: NSObject, NSApplicationDelegate {
    private var icons: [String: Icon] = [:]
    private var animation: Timer?
    private var awake: NSObjectProtocol?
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
            if knocks(chats) { Knock.play() }
            show(chats)
        } else {
            failures += 1
            if failures == 3 { show([]) }   // off Tailscale, or the server is down
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (failures < 3 ? 1 : 10)) {
            MainActor.assumeIsolated { self.ask() }
        }
    }

    /// Has a chat come to need him, or ended its turn, since the last answer?
    private func knocks(_ chats: [Chat]) -> Bool {
        let now = Dictionary(chats.map { ($0.id, $0.doing) }, uniquingKeysWith: { $1 })
        let needsHim = chats.contains { $0.doing == "waiting" && icons[$0.id]?.doing != .waiting }
        let ended = icons.contains { id, icon in
            !icon.isLeaving && icon.doing != .background && (now[id] ?? "background") == "background"
        }
        return needsHim || ended
    }

    private func show(_ chats: [Chat]) {
        for chat in chats {
            if let icon = icons[chat.id] { icon.update(chat) } else { icons[chat.id] = Icon(chat) }
        }
        let open = Set(chats.map { $0.id })
        for (id, icon) in icons where !open.contains(id) { icon.leave() }
        if !icons.isEmpty && animation == nil {
            // Without this macOS slows the timers of an app with no window, and the dots stutter.
            awake = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical], reason: "Moving the dots")
            let timer = Timer(timeInterval: 1 / framesPerSecond, repeats: true) { _ in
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
            if let awake { ProcessInfo.processInfo.endActivity(awake) }
            awake = nil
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
