// The animations. Six are Claude's own, as rebuilt in formulas by SentaCraft in corner-dots
// (see LICENSES.txt); agents, background and waiting are ours. Everything is in a square of
// 48 by 48 with y downwards, as there. To change one, edit it here and run build.sh again.
import Foundation

enum Doing: String, CaseIterable {
    case thinking, reading, web, editing, running, agents, background, waiting

    var label: String {
        switch self {
        case .thinking: return "Thinking"
        case .reading: return "Reading"
        case .web: return "On the web"
        case .editing: return "Editing"
        case .running: return "Running something"
        case .agents: return "Waiting for its agents"
        case .background: return "Waiting on a background task"
        case .waiting: return "Waiting for you"
        }
    }
}

struct Dot {
    var x: Double, y: Double
    var width: Double, height: Double   // from the centre, so radii
    var alpha = 1.0

    init(_ x: Double, _ y: Double, _ width: Double, _ height: Double? = nil, alpha: Double = 1) {
        (self.x, self.y, self.width, self.height, self.alpha) = (x, y, width, height ?? width, alpha)
    }

    func toward(_ b: Dot, _ t: Double) -> Dot {
        Dot(mix(x, b.x, t), mix(y, b.y, t), mix(width, b.width, t), mix(height, b.height, t), alpha: mix(alpha, b.alpha, t))
    }
}

private let turn = 2 * Double.pi

private func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { (1 - t) * a + t * b }

/// 0 at the start of a loop, 1 halfway, 0 at the end.
private func wave(_ u: Double) -> Double { (1 - cos(turn * u)) / 2 }

extension Doing {
    /// Seconds in one loop, and the points in it where the dots are nearly still, so it can be left.
    var loop: (seconds: Double, seams: [Double]) {
        switch self {
        case .thinking: return (3.6667, [0, 0.5])
        case .reading: return (2, [0, 0.5])
        case .web: return (0.6667, [0, 0.5])
        case .editing: return (2, [0, 0.333, 0.667])
        case .running: return (2.5, [0, 0.25, 0.5, 0.75])
        case .agents: return (2.8, [0])
        case .background: return (3, [0])
        case .waiting: return (1.2, [0])
        }
    }

    /// Only one dot, in the middle, so it can be left at any moment.
    var isSingle: Bool { self == .background || self == .waiting }

    /// Where the dots are. `at` counts loops since this began.
    func dots(_ at: Double) -> [Dot] {
        let u = at - at.rounded(.down)
        switch self {
        case .thinking:     // Claude's "think": a ring of three that spins, and tilts forwards and back
            let half = u < 0.5 ? 0.0 : 1.0
            let s = (u * 2).truncatingRemainder(dividingBy: 1)
            let spin = 2.475 - turn * (half + s - 0.383 * sin(turn * s) / turn)
            let bell = pow(sin(.pi * s), 2) * exp(-0.5 * pow((s - 0.365) / 0.182, 2))
            let tilt = (half == 0 ? -37.37 : 32.05) * .pi * bell / 180
            return (0..<3).map { k in
                let angle = spin + Double(k) * turn / 3
                let depth = 16.26 * sin(angle)
                let scale = 64.27 / (64.27 - depth * cos(tilt))
                return Dot(24 + 16.26 * cos(angle) * scale, 24 - depth * sin(tilt) * scale, 3.62 * scale)
            }

        case .reading:      // "read": three swing through the centre, small as they pass it
            return [30.0, 90, -30].enumerated().map { k, degrees in
                let angle = turn * (u + 0.67 - Double(k) / 6)
                let axis = degrees * .pi / 180
                return Dot(24 + 15.24 * sin(angle) * cos(axis), 24 + 15.24 * sin(angle) * sin(axis),
                           0.7 + 4.18 * abs(sin(angle + 0.134)))
            }

        case .web:          // "search": a flat carousel. Each dot is back in its own place after three loops
            let round = at - (at / 3).rounded(.down) * 3
            return [0, 2.0 / 3, 1.0 / 3].map { offset in
                let a = turn * (round / 3 + offset)
                let orbit = a + .pi / 6 * (1 - cos(a)) + .pi / (6 * 3.0.squareRoot()) * sin(a)
                let back = (1 - sin(orbit)) / 2
                return Dot(24 - 15.8 * cos(orbit), 24, 4.15 - 2 * pow(back, 3))
            }

        case .editing:      // "write": two quick hops each, one after another, stretching and squashing
            return (0..<3).map { k in
                let x = 6.95 + 17.05 * Double(k), floor = 28.65, r = 4.34
                let t = (u + 0.026 - Double(k) / 12 + 1).truncatingRemainder(dividingBy: 1)
                if t < 0.345 {
                    let q = t / 0.345, s = sin(.pi * q), land = max(0, (q - 0.72) / 0.28)
                    return Dot(x, floor - 15.48 * pow(s, 1.35), r, r + 1.29 * s - 1.09 * land * land)
                }
                if t < 0.686 {
                    let q = (t - 0.345) / (0.686 - 0.345), s = sin(.pi * q), leave = max(0, (0.22 - q) / 0.22)
                    return Dot(x, floor - 13.5 * pow(s, 1.35), r, r + 1.24 * s - 1.09 * leave * leave)
                }
                return Dot(x, floor, r)
            }

        case .running:      // "code": four on a square, and the pairs across it swap places in turn
            let beat = Int(u * 4)
            let t = u * 4 - Double(beat)
            let eased = t * t * t * (t * (6 * t - 15) + 10)
            let corners = [(-11.73, -11.9), (11.73, -11.9), (11.73, 11.9), (-11.73, 11.9)]
            return corners.enumerated().map { k, corner in
                let pair = k % 2
                let sign = ((beat + 1 - pair) / 2) % 2 == 1 ? -1.0 : 1.0
                let (x, y) = (corner.0 * sign, corner.1 * sign)
                let angle = beat % 2 == pair ? .pi * eased : 0
                let way = pair == 0 ? -1.0 : 1.0
                return Dot(24 + x * cos(angle) - way * 0.1 * y * sin(angle),
                           24 + y * cos(angle) + way * 0.81 * x * sin(angle),
                           4.4 + 0.34 * pow(sin(angle), 2))
            }

        case .agents:       // One dot sends three out on errands, and grows again as each comes home
            var left = 6.6 * 6.6
            var all = (0..<3).map { k -> Dot in
                let q = min(1, max(0, (u - 0.13 * Double(k)) / 0.66))
                let p = min(1, 1.3 * sin(.pi * q))
                let out = p * p * (3 - 2 * p)
                let angle = turn * (Double(k) / 3 - 0.25) + 1.5 * (q - 0.5)
                left -= pow(3.5 * out, 2)
                return Dot(24 + 15.5 * out * cos(angle), 24 + 15.5 * out * sin(angle), 3.5 * out)
            }
            all.append(Dot(24, 24, left.squareRoot()))      // what is out is missing from it
            return all

        case .background:   // One dot, breathing in shade more than in size
            return [Dot(24, 24, 6.2 - 0.5 * wave(u), alpha: 1 - 0.6 * wave(u))]

        case .waiting:      // The same one dot in yellow, beating, with a ring of light going out from it
            let beat = pow(sin(.pi * u), 2)
            return [Dot(24, 24, 6.2 + 13 * u, alpha: 0.45 * (1 - u) * min(1, u * 8)), Dot(24, 24, 6.2 + 2.6 * beat)]
        }
    }
}

/// Plays them one after another. To change, the dots go on to the next seam, close into one
/// dot in the middle, and open from it into the next, so that nothing jumps.
struct Player {
    private enum Phase { case opening, looping, closing, shrinking }

    private static let hub = Dot(24, 24, 4.1)
    private static let nothing = Dot(24, 24, 0)

    private(set) var doing: Doing
    private var next: Doing?
    private var leaving = false
    private var phase = Phase.opening
    private var at = 0.0            // loops since this one began
    private var spent = 0.0         // seconds in the current phase, when not looping
    private var start = nothing     // what it opens from

    init(_ doing: Doing) { self.doing = doing }

    mutating func show(_ wanted: Doing) {
        leaving = false
        next = wanted == doing ? nil : wanted
    }

    mutating func leave() {
        leaving = true
    }

    private mutating func enter(_ new: Phase) {
        phase = new
        spent = 0
    }

    private mutating func open() {
        doing = next ?? doing
        next = nil
        at = 0
        enter(.opening)
    }

    /// Moves on by so many seconds. Nil once it has left.
    mutating func advance(_ seconds: Double) -> [Dot]? {
        var left = seconds
        while true {
            if phase == .looping {
                // He should see at once that he is needed, and one dot has no seam to wait for.
                if leaving || next == .waiting || next != nil && doing.isSingle { enter(.closing); continue }
                let (length, seams) = doing.loop
                let end = at + left / length
                let seam = seams.map { (at - $0).rounded(.down) + 1 + $0 }.min()!
                guard next != nil, seam <= end else {
                    at = end
                    return doing.dots(at)
                }
                left -= (seam - at) * length
                at = seam
                enter(.closing)
            }
            let length = phase == .opening ? 0.22 : 0.18
            if spent + left < length {
                spent += left
                let t = spent / length
                switch phase {
                case .opening:
                    return doing.dots(0).map { start.toward($0, 1 - pow(1 - t, 3)) }
                case .closing:
                    let eased = t < 0.5 ? 4 * t * t * t : 1 - pow(2 - 2 * t, 3) / 2
                    return doing.dots(at).map { $0.toward(Player.hub, eased) }
                default:
                    return [Player.hub.toward(Player.nothing, t)]
                }
            }
            left -= length - spent
            switch phase {
            case .opening:
                enter(.looping)
            case .closing:
                start = Player.hub
                if leaving { enter(.shrinking) } else { open() }
            default:
                if leaving { return nil }
                start = Player.nothing
                open()
            }
        }
    }
}
