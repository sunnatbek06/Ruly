import Foundation

enum Mode: String, CaseIterable, Codable, Identifiable {
    case classic, chaos, hardcore, zen
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var description: String {
        switch self {
        case .classic: return "Learn all eight rules solo. Then face pairs, trios and four."
        case .chaos: return "Eight solo rounds at 8s each. Then the combinations begin."
        case .hardcore: return "Faster blocks, tighter dodges. Freezing costs double."
        case .zen: return "Five solo rules, then pairs. Hits cost 120 points. Keep going."
        }
    }
    var symbol: String {
        switch self {
        case .classic: return "bolt.fill"
        case .chaos: return "tornado"
        case .hardcore: return "flame.fill"
        case .zen: return "leaf.fill"
        }
    }
    var interval: CGFloat {
        switch self {
        case .classic: return 15
        case .chaos: return 8
        case .hardcore: return 12
        case .zen: return 20
        }
    }
    var rampDuration: CGFloat {
        // Reach top obstacle speed only once the final tier is in play.
        interval * CGFloat(pool.count + 1 + (limit - 2) * RuleCycle.roundsPerTier)
    }
    var limit: Int { self == .zen ? 2 : 4 }
    var speed: CGFloat { self == .hardcore ? 1.25 : self == .zen ? 0.74 : 1 }
    var spacing: CGFloat { self == .hardcore ? 0.86 : self == .zen ? 1.22 : 1 }
    var freezeRate: CGFloat { self == .hardcore ? 180 : self == .zen ? 0 : 90 }
    var pool: [Rule] {
        self == .zen ? [.gravity, .double, .bounce, .rotate, .ghost] : Rule.allCases
    }
}

/// A fixed course or a local daily course, with one stage selected for play.
struct Challenge: Identifiable, Equatable {
    enum Goal: Equatable {
        case survive(Int), graze(Int), score(Int), rounds(Int)
        case streak(Int), combo(Int), crossings(Int)
        var target: Int {
            switch self {
            case .survive(let n), .graze(let n), .score(let n), .rounds(let n),
                 .streak(let n), .combo(let n), .crossings(let n): return n
            }
        }
        var instruction: String {
            switch self {
            case .survive: return "Survive \(target) seconds"
            case .graze: return "Skim past \(target) obstacles"
            case .score: return "Score \(target.formatted()) points"
            case .rounds: return "Finish \(target) solo rounds"
            case .streak: return "Go \(target)s without freezing"
            case .combo: return "Chain \(target) close calls"
            case .crossings: return "Reach \(target) lit sides"
            }
        }
        var tip: String? {
            switch self {
            case .rounds: return "Each rule lasts 8 seconds"
            case .streak: return "A long lift resets the timer"
            case .combo: return "Keep gaps under 6 seconds"
            case .crossings: return "Stay in each cyan strip for 1s"
            default: return nil
            }
        }
        func progress(_ game: Game) -> Int {
            switch self {
            case .survive: return Int(game.clock)
            case .graze: return game.nearMisses
            case .score: return Int(game.score)
            case .rounds: return Int((game.clock + 0.000001) / game.plan.interval)
            case .streak: return Int(game.streakTime)
            case .combo: return game.combo
            case .crossings: return game.crossings
            }
        }
        func label(_ game: Game) -> String {
            let unit: String
            switch self {
            case .survive: unit = "SECONDS"
            case .graze: unit = "CLOSE CALLS"
            case .score: unit = "POINTS"
            case .rounds: unit = "ROUNDS"
            case .streak: unit = "NO FREEZE  ·  SEC"
            case .combo:
                unit = game.combo > 0 && !game.isOver ? "\(Int(ceil(game.comboLeft)))s LEFT  ·  CHAIN" : "CHAIN"
            case .crossings: unit = "SIDES"
            }
            return "\(unit)   \(min(progress(game), target)) / \(target)"
        }
    }

    struct Stage: Equatable {
        let mode: Mode
        let goal: Goal
        let rules: [Rule]
        let seed: UInt64?

        init(_ mode: Mode, _ goal: Goal, _ rules: [Rule], seed: UInt64? = nil) {
            self.seed = seed
            self.mode = mode
            self.goal = goal
            self.rules = rules
        }
    }

    let courseID: String
    let name: String
    private let stages: [Stage]
    private let baseSeed: UInt64
    private(set) var number = 1

    init(_ id: String, _ name: String, _ seed: UInt64, _ first: Stage, _ second: Stage, _ third: Stage) {
        courseID = id
        self.name = name
        baseSeed = seed
        stages = [first, second, third]
    }

    // Keep original record keys and seeds for all existing first stages.
    var id: String { number == 1 ? courseID : "\(courseID)-s\(number)" }
    var seed: UInt64 { stages[number - 1].seed ?? (baseSeed &+ UInt64(number - 1) &* 1_000_003) }
    var mode: Mode { stages[number - 1].mode }
    var goal: Goal { stages[number - 1].goal }
    var sequence: [Rule] { stages[number - 1].rules }
    var isDaily: Bool { courseID.hasPrefix("day-") }
    var title: String { "\(name) · \(number)/3" }
    var sequenceLabel: String { sequence.map { $0.title.capitalized }.joined(separator: " → ") }
    var detail: String {
        let extra = sequenceLabel
        return goal.instruction + (extra.isEmpty ? "" : "  ·  \(extra)")
    }

    func stage(_ n: Int) -> Challenge {
        precondition((1...3).contains(n))
        var copy = self
        copy.number = n
        return copy
    }
    var allStages: [Challenge] { (1...3).map(stage) }
    var next: Challenge? { number < 3 ? stage(number + 1) : nil }

    static let courses: [Challenge] = [
        .init("up", "Going up", 733,
              .init(.classic, .survive(20), [.gravity]),
              .init(.classic, .survive(28), [.gravity, .double]),
              .init(.hardcore, .survive(36), [.gravity, .double, .move])),
        .init("close", "Just a whisker", 1259,
              .init(.classic, .graze(3), [.double]),
              .init(.classic, .graze(5), [.double, .move]),
              .init(.chaos, .graze(7), [.double, .bounce], seed: 2_001_266)),
        .init("loop", "In my shadow", 921,
              .init(.classic, .score(1500), [.ghost]),
              .init(.classic, .score(2400), [.ghost, .move]),
              .init(.hardcore, .score(3300), [.ghost, .bounce])),
        .init("rush", "Full house", 55,
              .init(.chaos, .rounds(4), [.gravity]),
              .init(.chaos, .rounds(6), [.bounce], seed: 1_000_059),
              .init(.chaos, .rounds(8), [.double])),
        .init("night", "Night flight", 421,
              .init(.classic, .survive(30), [.blackout, .move]),
              .init(.classic, .survive(36), [.blackout, .move, .gravity]),
              .init(.hardcore, .survive(42), [.blackout, .move, .bounce])),
        .init("rebound", "Ricochet", 114,
              .init(.hardcore, .score(2500), [.bounce]),
              .init(.hardcore, .score(3300), [.bounce, .gravity]),
              .init(.hardcore, .score(4200), [.bounce, .gravity, .move], seed: 2_000_121)),
        .init("switch", "Switchback", 274,
              .init(.classic, .crossings(4), [.mirror]),
              .init(.classic, .crossings(6), [.mirror, .gravity]),
              .init(.hardcore, .crossings(8), [.mirror, .bounce])),
        .init("steady", "Steady hand", 821,
              .init(.classic, .streak(14), [.move]),
              .init(.classic, .streak(22), [.move, .bounce]),
              .init(.chaos, .streak(30), [.move, .ghost])),
        .init("spin", "Spin cycle", 356,
              .init(.classic, .survive(16), [.rotate]),
              .init(.classic, .survive(24), [.rotate, .gravity]),
              .init(.hardcore, .survive(32), [.rotate, .bounce])),
        .init("chain", "Hot streak", 296,
              .init(.classic, .combo(2), []),
              .init(.classic, .combo(3), [.double]),
              .init(.classic, .combo(4), [.double, .move])),
        .init("alarm", "Four alarm", 432,
              .init(.classic, .survive(24), [.gravity, .move, .bounce, .double], seed: 433),
              .init(.classic, .survive(32), [.gravity, .move, .bounce, .ghost], seed: 1_000_437),
              .init(.chaos, .survive(40), [.move, .ghost, .blackout, .gravity], seed: 2_000_440))
    ]

    static func daily(_ date: Date = Date(), zone: TimeZone = .current) -> Challenge {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let parts = cal.dateComponents([.year, .month, .day], from: date)
        let key = (parts.year ?? 2000) * 10000 + (parts.month ?? 1) * 100 + (parts.day ?? 1)
        // Use the local weekday, just like the local date in the save key.
        let weekday = cal.component(.weekday, from: date) - 1
        let dailySet: [(String, Mode, [Goal], [Rule], Rule, Rule)] = [
            ("Moonwalk", .classic, [.survive(25), .survive(32), .survive(40)], [.gravity, .double], .move, .bounce),
            ("After dark", .classic, [.score(1200), .score(1900), .score(2700)], [.blackout, .ghost], .move, .gravity),
            ("On the run", .chaos, [.survive(24), .survive(30), .survive(38)], [.move], .gravity, .bounce),
            ("Wrong way", .classic, [.survive(22), .survive(28), .survive(35)], [.mirror, .gravity], .move, .bounce),
            ("Fast lane", .hardcore, [.score(1600), .score(2300), .score(3200)], [.move], .bounce, .gravity),
            ("Slow spin", .classic, [.survive(25), .survive(31), .survive(38)], [.rotate], .move, .gravity),
            ("Pinball wizard", .classic, [.graze(2), .graze(4), .graze(6)], [.bounce, .double], .move, .gravity)
        ]
        let (name, mode, goals, rules, second, third) = dailySet[weekday]
        return Challenge("day-\(key)", name, UInt64(key),
                         .init(mode, goals[0], rules), .init(mode, goals[1], rules + [second]),
                         .init(mode, goals[2], rules + [second, third]))
    }
}

struct RunPlan: Equatable {
    let mode: Mode
    let seed: UInt64
    let challenge: Challenge?

    var interval: CGFloat {
        guard let challenge else { return mode.interval }
        if challenge.courseID == "alarm" {
            return CGFloat(challenge.goal.target) / CGFloat(challenge.sequence.count)
        }
        return challenge.sequence.count > 1 ? min(8, mode.interval) : mode.interval
    }

    var deadline: CGFloat? {
        switch challenge?.goal {
        case .rounds(let n): return CGFloat(n) * interval
        case .survive(let n): return CGFloat(n)
        default: return nil
        }
    }

    init(mode: Mode = .classic, seed: UInt64 = .random(in: 0 ... .max)) {
        self.mode = mode
        self.seed = seed
        challenge = nil
    }
    init(course: Challenge) {
        mode = course.mode
        seed = course.seed
        challenge = course
    }
}

enum Finish: Equatable {
    case obstacle(Obstacle.Kind), ghost, still, cleared, retired

    var explanation: String {
        switch self {
        case .obstacle(.gate): return "You clipped the gate"
        case .obstacle(.bar): return "You hit a bar"
        case .obstacle(.triangle): return "You hit a triangle"
        case .obstacle(.block): return "You hit a block"
        case .ghost: return "Your ghost caught you"
        case .still: return "The ring closed"
        case .cleared: return "Challenge complete!"
        case .retired: return "Run ended"
        }
    }
}
