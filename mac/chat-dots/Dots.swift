// The animations: where each dot is at a moment, in a square from 0 to 1, y upwards.
// One pattern per thing a chat can be doing. Change one here and run build.sh again.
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
    var x: Double, y: Double, radius: Double, alpha: Double
}

/// 0 to 1 and back over one turn of `phase`, easing at both ends.
private func wave(_ phase: Double) -> Double { (1 - cos(phase * 2 * .pi)) / 2 }

private func ease(_ p: Double) -> Double { p * p * (3 - 2 * p) }

func dots(_ doing: Doing, at t: Double) -> [Dot] {
    (0..<3).map { i in
        let n = Double(i), third = n / 3
        switch doing {
        case .thinking:
            // Circle each other, and every few seconds fall together and come apart.
            let apart = 1 - pow(wave(t / 4.2), 5)
            let angle = (t / 1.7 + third) * 2 * .pi
            return Dot(x: 0.5 + 0.29 * apart * cos(angle), y: 0.5 + 0.29 * apart * sin(angle),
                       radius: 0.135 + 0.05 * (1 - apart), alpha: 1)
        case .reading:
            // A row, lit from left to right like a line of text.
            let lit = pow(wave(t / 1.3 - n * 0.2), 2)
            return Dot(x: 0.18 + 0.32 * n, y: 0.5, radius: 0.09 + 0.05 * lit, alpha: 0.35 + 0.65 * lit)
        case .web:
            // Round a globe seen from the side: small and faint at the back.
            let angle = (t / 2.0 + third) * 2 * .pi
            let near = (1 - sin(angle)) / 2
            return Dot(x: 0.5 + 0.36 * cos(angle), y: 0.5 + 0.13 * sin(angle),
                       radius: 0.07 + 0.075 * near, alpha: 0.35 + 0.65 * near)
        case .editing:
            // Hop one after another, like keys.
            let p = (t / 1.0 - n * 0.17).truncatingRemainder(dividingBy: 1)
            let turn = p < 0 ? p + 1 : p
            let up = turn < 0.45 ? sin(turn / 0.45 * .pi) : 0
            return Dot(x: 0.18 + 0.32 * n, y: 0.36 + 0.3 * up, radius: 0.125, alpha: 1)
        case .running:
            // A triangle that turns in steps, like a machine.
            let step = t / 0.7
            let angle = (step.rounded(.down) + ease(min(1, (step - step.rounded(.down)) / 0.6))) / 6 + third
            return Dot(x: 0.5 + 0.29 * sin(angle * 2 * .pi), y: 0.5 + 0.29 * cos(angle * 2 * .pi),
                       radius: 0.125, alpha: 1)
        case .agents:
            // One in the middle, two circling it.
            if i == 0 { return Dot(x: 0.5, y: 0.5, radius: 0.15, alpha: 1) }
            let angle = (t / 1.5 + n / 2) * 2 * .pi
            return Dot(x: 0.5 + 0.36 * cos(angle), y: 0.5 + 0.36 * sin(angle), radius: 0.085, alpha: 0.85)
        case .background:
            // Three resting side by side, the outer two swinging out in turn, like a cradle.
            let turn = (t / 2.2).truncatingRemainder(dividingBy: 1) * 2
            let out = turn < 1 ? (i == 0 ? sin(turn * .pi) : 0) : (i == 2 ? sin((turn - 1) * .pi) : 0)
            let outward = Double(i - 1)
            return Dot(x: 0.5 + 0.21 * outward + 0.16 * out * outward, y: 0.44 + 0.2 * out * out,
                       radius: 0.1, alpha: 0.75)
        case .waiting:
            // A row that stays put and breathes. Drawn in yellow.
            let b = wave(t / 1.8)
            return Dot(x: 0.18 + 0.32 * n, y: 0.5, radius: 0.11 + 0.03 * b, alpha: 0.55 + 0.45 * b)
        }
    }
}
