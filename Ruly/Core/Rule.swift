import Foundation

enum Rule: Int, CaseIterable {
    case gravity, double, move, rotate, ghost, mirror, blackout, bounce

    /// Shown on the warning banner.
    var title: String {
        switch self {
        case .gravity: return "GRAVITY REVERSES"
        case .double: return "DOUBLE SIZE"
        case .move: return "KEEP MOVING"
        case .rotate: return "THE WORLD TURNS"
        case .ghost: return "YOUR PAST HUNTS YOU"
        case .mirror: return "MIRRORED CONTROLS"
        case .blackout: return "BLACKOUT"
        case .bounce: return "BOUNCY WALLS"
        }
    }

    var adjective: String {
        switch self {
        case .gravity: return "Upside-Down"
        case .double: return "Giant"
        case .move: return "Restless"
        case .rotate: return "Spinning"
        case .ghost: return "Haunted"
        case .mirror: return "Mirrored"
        case .blackout: return "Pitch-Black"
        case .bounce: return "Bouncy"
        }
    }

    var noun: String {
        switch self {
        case .gravity: return "Uprising"
        case .double: return "Giant"
        case .move: return "Rush"
        case .rotate: return "Spin"
        case .ghost: return "Haunting"
        case .mirror: return "Mirror"
        case .blackout: return "Blackout"
        case .bounce: return "Pinball"
        }
    }

    /// "Giant Haunted Blackout": the newest rule is the noun, the two before it describe it.
    static func runName(for rules: [Rule]) -> String {
        guard let last = rules.last else { return "Just Warming Up" }
        let before = rules.dropLast().suffix(2)
        if before.isEmpty { return "Pure " + last.noun }
        return (before.map(\.adjective) + [last.noun]).joined(separator: " ")
    }
}

/// Small seedable generator, so tests can replay the same run.
struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// One seeded sequence per run. Obstacle randomness never affects the order of the rules.
struct RuleCycle {
    private let mode: Mode
    private let opening: [Rule]
    private var random: SeededRandom
    private var retired: Rule?
    private var combinations = Set<Set<Rule>>()
    private(set) var turn = 0
    private(set) var active: [Rule] = []
    private(set) var seen: Set<Rule> = []

    init(_ plan: RunPlan) {
        mode = plan.mode
        opening = plan.challenge?.sequence ?? []
        random = SeededRandom(seed: plan.seed)
    }

    static let roundsPerTier = 4
    var nextCount: Int {
        if turn < mode.pool.count { return 1 }
        return min(mode.limit, 2 + (turn - mode.pool.count) / Self.roundsPerTier)
    }

    var announcement: String {
        switch nextCount {
        case 1: return "SOLO  ·  \(turn + 1) / \(mode.pool.count)"
        case 2: return "TWO RULES"
        case 3: return "THREE RULES"
        default: return "FOUR RULES"
        }
    }

    mutating func draw() -> Rule {
        if turn < opening.count { return opening[turn] }
        let available = mode.pool.filter { !active.contains($0) }
        let unseen = available.filter { !seen.contains($0) }
        if let solo = unseen.randomElement(using: &random) { return solo }

        // Add one rule on promotion. Otherwise replace just the oldest.
        let kept = Set(active.suffix(nextCount - 1))
        let options = available.filter { rule in
            rule != retired && !(rule == .mirror && kept.contains(.rotate)) &&
                !(rule == .rotate && kept.contains(.mirror))
        }
        let fresh = options.filter { !combinations.contains(kept.union([$0])) }
        return (fresh.isEmpty ? options : fresh).randomElement(using: &random)!
    }

    @discardableResult
    mutating func activate(_ rule: Rule) -> Rule? {
        guard !active.contains(rule) else { return nil }
        let outgoing = active.count == nextCount ? active.removeFirst() : nil
        retired = outgoing
        active.append(rule)
        seen.insert(rule)
        turn += 1
        if active.count > 1 { combinations.insert(Set(active)) }
        return outgoing
    }
}
