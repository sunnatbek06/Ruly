import Foundation

struct RunSummary: Equatable {
    let plan: RunPlan
    let score: Int
    let time: Double
    let closeCalls: Int
    let rules: [Rule]
    let encountered: Set<Rule>
    let finish: Finish
    let goalProgress: String?
}

struct RunResult: Equatable {
    let summary: RunSummary
    let best: Int
    let newBest: Bool
    let newBadges: [Badge]
    let newReward: Cosmetic?
}

struct Records: Codable, Equatable {
    struct Stats: Codable, Equatable {
        var best = 0
        var runs = 0
        var longest = 0.0
        var seconds = 0.0
        var closeCalls = 0
        var rulesSeen = Set<Int>()
        var bestStack = 0
        mutating func add(_ r: RunSummary) {
            runs += 1
            longest = max(longest, r.time)
            seconds += r.time
            best = max(best, r.score)
            closeCalls += r.closeCalls
            bestStack = max(bestStack, r.rules.count)
            rulesSeen.formUnion(r.encountered.map(\.rawValue))
        }
    }
    var selected = Mode.classic
    var total = Stats()
    private var modes = [String: Stats]()
    private var courseBests = [String: Int]()
    private(set) var cleared = Set<String>()
    private(set) var dailyClears = 0
    private(set) var dailyIDs = Set<String>()

    // Optional IDs keep pre-collection saves decodable. Unknown selections fall back safely.
    private var ballID: String?
    private var trailID: String?

    func equipped(_ kind: Cosmetic.Kind) -> Cosmetic {
        let id = kind == .ball ? ballID : trailID
        if let id, let item = Cosmetic.fromStageID(id), item.kind == kind, owns(item) { return item }
        return kind == .ball ? .originalBall : .originalTrail
    }

    mutating func equip(_ item: Cosmetic) {
        guard owns(item) else { return }
        switch item.kind {
        case .ball: ballID = item.source?.id
        case .trail: trailID = item.source?.id
        }
    }

    func stats(_ mode: Mode) -> Stats { modes[mode.rawValue] ?? Stats() }
    func best(_ plan: RunPlan) -> Int {
        if let c = plan.challenge { return courseBests[c.id] ?? 0 }
        return stats(plan.mode).best
    }
    func completed(_ c: Challenge) -> Bool { c.isDaily ? dailyIDs.contains(c.id) : cleared.contains(c.id) }
    func unlocked(_ c: Challenge) -> Bool {
        c.number == 1 || completed(c.stage(c.number - 1))
    }
    func nextStage(for c: Challenge) -> Challenge {
        c.allStages.first(where: { !completed($0) }) ?? c.stage(3)
    }
    var clearedStages: Int {
        Challenge.courses.flatMap(\.allStages).filter(completed).count
    }
    var modesPlayed: Int { Mode.allCases.filter { stats($0).runs > 0 }.count }
    var badges: [Badge] { Badge.allCases.filter { $0.earned(self) } }

    mutating func record(_ run: RunSummary) -> RunResult {
        let previous = best(run.plan)
        let before = badges
        var reward: Cosmetic?
        if run.time > 0 {
            total.add(run)
            if let course = run.plan.challenge {
                courseBests[course.id] = max(previous, run.score)
                if run.finish == .cleared && !completed(course) {
                    reward = Cosmetic.reward(for: course)
                    if course.isDaily {
                        // A date counts once even if all three stages are replayed.
                        dailyIDs.insert(course.id)
                        if course.number == 1 { dailyClears += 1 }
                    } else {
                        cleared.insert(course.id)
                    }
                }
            } else {
                modes[run.plan.mode.rawValue, default: Stats()].add(run)
            }
        }
        return RunResult(summary: run, best: best(run.plan), newBest: best(run.plan) > previous,
                         newBadges: badges.filter { !before.contains($0) }, newReward: reward)
    }

    private static let key = "omr.progress.1"
    static func load(from defaults: UserDefaults = .standard) -> Records {
        var records = Records()
        if let data = defaults.data(forKey: key), let saved = try? JSONDecoder().decode(Records.self, from: data) {
            records = saved
        }
        // v1.0 stored a single high score and a separate "muted" preference.
        let best = max(records.stats(.classic).best, defaults.integer(forKey: "best"))
        records.modes[Mode.classic.rawValue, default: Stats()].best = best
        records.total.best = max(records.total.best, best)
        return records
    }
    func save(to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.key)
        defaults.set(stats(.classic).best, forKey: "best")
    }
}

enum Badge: String, CaseIterable, Identifiable {
    case first, stack, dodge, explorer, marathon, allModes, daily, master, allStages
    var id: String { rawValue }
    var title: String {
        switch self {
        case .first: return "Liftoff"
        case .stack: return "Four of a kind"
        case .dodge: return "Close shave"
        case .explorer: return "Rule collector"
        case .marathon: return "Minute hand"
        case .allModes: return "All-rounder"
        case .daily: return "Day tripper"
        case .master: return "Clear skies"
        case .allStages: return "Unruly"
        }
    }
    var symbol: String {
        switch self {
        case .first: return "paperplane.fill"
        case .stack: return "square.stack.3d.up.fill"
        case .dodge: return "wind"
        case .explorer: return "sparkles"
        case .marathon: return "stopwatch.fill"
        case .allModes: return "square.grid.2x2.fill"
        case .daily: return "sun.max.fill"
        case .master: return "crown.fill"
        case .allStages: return "trophy.fill"
        }
    }
    var goal: String {
        switch self {
        case .first: return "Finish your first run"
        case .stack: return "Stack four rules"
        case .dodge: return "Collect 25 close calls"
        case .explorer: return "Encounter all eight rules"
        case .marathon: return "Last 60 seconds in Classic"
        case .allModes: return "Play every free-play mode"
        case .daily: return "Complete a daily challenge"
        case .master: return "Clear Stage 1 in six courses"
        case .allStages: return "Clear every permanent stage"
        }
    }
    func progress(_ r: Records) -> (value: Int, target: Int) {
        switch self {
        case .first: return (r.total.runs, 1)
        case .stack: return (r.total.bestStack, 4)
        case .dodge: return (r.total.closeCalls, 25)
        case .explorer: return (r.total.rulesSeen.count, Rule.allCases.count)
        case .marathon: return (Int(r.stats(.classic).longest), 60)
        case .allModes: return (r.modesPlayed, Mode.allCases.count)
        case .daily: return (r.dailyClears, 1)
        case .master: return (Challenge.courses.filter(r.completed).count, 6)
        case .allStages: return (r.clearedStages, Challenge.courses.count * 3)
        }
    }
    func earned(_ r: Records) -> Bool {
        let p = progress(r)
        return p.value >= p.target
    }
}
