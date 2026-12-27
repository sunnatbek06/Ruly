import XCTest
@testable import GameCore

final class Version11Tests: XCTestCase {
    private let frame: CGFloat = 1 / 120
    private func make(_ mode: Mode = .classic, course: Challenge? = nil, seed: UInt64 = 42) -> Game {
        let size = CGSize(width: 402, height: 874)
        let plan = course.map { RunPlan(course: $0) } ?? RunPlan(mode: mode, seed: seed)
        let g = Game(size: size, playArea: Playfield.area(size: size, top: 375, bottom: -403), plan: plan)
        g.touching = true
        g.drag(0, 0)
        return g
    }

    func testDoubleSizeFitsAndCannotHideUnderWarning() {
        for h: CGFloat in [667, 812, 874, 932] {
            let size = CGSize(width: h == 667 ? 375 : 402, height: h)
            let top = h / 2 - 62, bottom = -h / 2 + 34
            let g = Game(size: size, playArea: Playfield.area(size: size, top: top, bottom: bottom))
            g.start(.double)
            g.touching = true
            for i in 0..<55 {
                let sign: CGFloat = i < 38 ? 1 : -1
                g.drag(600 * sign, 900 * sign)
                g.update(frame)
                XCTAssertLessThanOrEqual(abs(g.ball.x) + g.ballRadius, size.width / 2)
                XCTAssertLessThan(g.ball.y + g.ballRadius, top - Playfield.warningCenter - Playfield.bannerHeight / 2)
                XCTAssertGreaterThan(g.ball.y - g.ballRadius, bottom + 45)
            }
            XCTAssertEqual(g.ballRadius, 21)
        }
    }

    func testKeepMovingAcceptsTightCirclesAndRejectsJitter() {
        for radius: CGFloat in [15, 0.5] {
            let g = make()
            g.start(.move)
            let p = g.ball
            for i in 1...260 {
                let a = CGFloat(i) * 2 * .pi / 120
                g.drag((p.x + radius * (1 - cos(a)) - g.ball.x) / 1.3, (p.y + radius * sin(a) - g.ball.y) / 1.3)
                g.update(frame)
            }
            XCTAssertEqual(g.finish, radius > 1 ? nil : .still)
        }
    }

    func testFastGhostCannotTunnelBetweenFrames() {
        for hz in [30, 60, 120] {
            let g = make()
            g.start(.ghost)
            for i in 1...hz*3 {
                let x: CGFloat = i < hz / 2 ? -30 : i < hz * 24 / 10 ? 30 : 0
                g.drag((x - g.ball.x) / 1.3, 0)
                g.update(1 / CGFloat(hz))
            }
            XCTAssertEqual(g.finish, .ghost)
            XCTAssertEqual(g.clock, 2.7, accuracy: 0.04)
            XCTAssertEqual(g.events.filter { $0 == .died }.count, 1)
        }
    }

    func testRelativeContactHandlesSwapsAndNearMisses() {
        let a = CGPoint(x: -30, y: 0), b = CGPoint(x: 30, y: 0)
        XCTAssertNotNil(Game.contact(from: a, to: b, ghostFrom: b, ghostTo: a, diameter: 17))
        XCTAssertNil(Game.contact(from: a, to: b, ghostFrom: CGPoint(x: 30, y: 18),
                                  ghostTo: CGPoint(x: -30, y: 18), diameter: 17))
    }

    func testLastDragAppliedOnceOnLiftButDiscardedOnCancel() {
        let g = make()
        g.drag(15, 0)
        g.lift()
        g.update(frame)
        XCTAssertEqual(g.ball.x, 19.5)
        XCTAssertEqual(g.clock, 0)
        XCTAssertEqual(g.ballPosition(secondsAgo: 0), g.ball)
        g.touching = true
        g.drag(10, 0)
        g.lift(cancelled: true)
        XCTAssertEqual(g.ball.x, 19.5)
    }

    func testModesHaveSeparateTimingAndFreezeCost() {
        for mode in Mode.allCases {
            let g = make(mode)
            for _ in 0..<300 { g.update(frame) }
            let score = g.score
            g.lift()
            for _ in 0..<60 { g.update(frame) }
            XCTAssertEqual(g.score, score - mode.freezeRate * 0.35, accuracy: 0.01)
            XCTAssertEqual(g.clock, 2.5, accuracy: 0.001)
            XCTAssertEqual(mode.interval, [Mode.classic: 15, .chaos: 8, .hardcore: 12, .zen: 20][mode])
        }
    }

    func testZenSurvivesAndLimitsRules() {
        let g = make(.zen)
        g.start(.ghost)
        for _ in 0..<180 { g.update(frame) }
        XCTAssertTrue(g.protection > 0)
        XCTAssertEqual(g.events.filter { $0 == .bumped }.count, 1)
        for _ in 0..<12000 {
            g.update(frame)
            XCTAssertLessThanOrEqual(g.rules.count, 2)
            XCTAssertFalse(g.isOver)
        }
        XCTAssertGreaterThan(g.encountered.count, 2)
    }

    func testReplayAndRetirementCooldown() {
        let a = make(.zen), b = make(.zen)
        var retired: Rule?
        for _ in 0..<14000 {
            a.update(frame)
            b.update(frame)
            for event in a.events {
                if case .ended(let r) = event { retired = r }
                if case .warned(let r) = event {
                    XCTAssertNotEqual(retired, r)
                    XCTAssertFalse(a.has(r))
                }
            }
            a.events = []
            XCTAssertEqual(a.rules, b.rules)
        }
        XCTAssertNotNil(retired)
        XCTAssertEqual(a.obstacles.map(\.position), b.obstacles.map(\.position))
    }

    func testChallengeSuccessStopsClockAndIsNotADeath() {
        let stage = Challenge.Stage(.classic, .survive(1), [.double])
        let c = Challenge("test", "Trial", 5, stage, stage, stage)
        let g = make(course: c)
        for _ in 0..<360 { g.update(frame) }
        XCTAssertTrue(g.isOver)
        XCTAssertEqual(g.clock, 1, accuracy: 0.01)
        XCTAssertEqual(g.finish, .cleared)
        XCTAssertEqual(g.events.filter { $0 == .cleared }.count, 1)
        XCTAssertFalse(g.events.contains(.died))
        XCTAssertEqual(g.summary.goalProgress, "SECONDS   1 / 1")
    }

    func testCoursesAndLocalDaily() {
        let utc = TimeZone(secondsFromGMT: 0)!
        let d = Date(timeIntervalSince1970: 1_800_000_000)
        let c = Challenge.daily(d, zone: utc)
        XCTAssertEqual(c, Challenge.daily(d.addingTimeInterval(10), zone: utc))
        XCTAssertNotEqual(c.seed, Challenge.daily(d.addingTimeInterval(86400), zone: utc).seed)
        XCTAssertEqual(Set(Challenge.courses.map(\.id)).count, 11)
        for course in Challenge.courses {
            let g = make(course: course)
            XCTAssertEqual(Array(course.sequence.prefix(1)), g.rules)
            XCTAssertEqual(course.seed, g.plan.seed)
            XCTAssertEqual(course.goal.progress(g), 0)
        }
    }

    func testMigrationRecordsAndUniqueAchievements() throws {
        let key = "test-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        defaults.set(624, forKey: "best")
        defaults.set(true, forKey: "muted")
        var r = Records.load(from: defaults)
        XCTAssertEqual(r.stats(.classic).best, 624)
        let course = Challenge.daily()
        func summary(_ plan: RunPlan) -> RunSummary {
            RunSummary(plan: plan, score: 1800, time: 25, closeCalls: 3, rules: [.double],
                       encountered: [.double], finish: plan.challenge == nil ? .retired : .cleared, goalProgress: nil)
        }
        let first = r.record(summary(RunPlan(mode: .chaos)))
        XCTAssertTrue(first.newBadges.contains(.first))
        XCTAssertEqual(r.stats(.chaos).best, 1800)
        XCTAssertEqual(r.stats(.classic).best, 624)
        let day = r.record(summary(RunPlan(course: course)))
        XCTAssertEqual(day.newBadges, [.daily])
        XCTAssertTrue(r.record(summary(RunPlan(course: course))).newBadges.isEmpty)
        XCTAssertEqual(r.dailyClears, 1)
        XCTAssertEqual(r.total.runs, 3)
        XCTAssertEqual(r.total.closeCalls, 9)
        r.selected = .hardcore
        r.save(to: defaults)
        XCTAssertEqual(r, Records.load(from: defaults))
        XCTAssertTrue(defaults.bool(forKey: "muted"))
        XCTAssertEqual(defaults.integer(forKey: "best"), 624)
    }

    private func run(_ c: Challenge, _ score: Int = 100, _ finish: Finish = .cleared) -> RunSummary {
        RunSummary(plan: RunPlan(course: c), score: score, time: 20, closeCalls: 2, rules: Array(c.sequence.prefix(1)),
                   encountered: Set(c.sequence.prefix(1)), finish: finish, goalProgress: nil)
    }

    func testStageUnlocksAndLegacyProgress() throws {
        let key = "stages-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        let c = Challenge.courses[0]
        var r = Records.load(from: defaults)
        XCTAssertTrue(r.unlocked(c))
        XCTAssertFalse(r.unlocked(c.stage(2)))
        _ = r.record(run(c, 900, .retired))
        XCTAssertFalse(r.unlocked(c.stage(2)))
        for course in Challenge.courses.prefix(6) { _ = r.record(run(course)) }
        r.save(to: defaults)
        let data = try XCTUnwrap(defaults.data(forKey: "omr.progress.1"))
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(saved["cleared"] as? [String] ?? []), ["up", "close", "loop", "rush", "night", "rebound"])
        r = Records.load(from: defaults)
        XCTAssertTrue(r.badges.contains(.master))
        XCTAssertTrue(r.unlocked(c.stage(2)))
        XCTAssertFalse(r.unlocked(c.stage(3)))
        XCTAssertEqual(r.nextStage(for: c), c.stage(2))
        _ = r.record(run(c.stage(2), 800))
        _ = r.record(run(c.stage(2), 700))
        XCTAssertTrue(r.unlocked(c.stage(3)))
        XCTAssertEqual(r.best(RunPlan(course: c)), 900)
        XCTAssertEqual(r.best(RunPlan(course: c.stage(2))), 800)
        XCTAssertEqual(r.best(RunPlan(course: c.stage(3))), 0)
        XCTAssertEqual(r.clearedStages, 7)
        XCTAssertFalse(r.badges.contains(.allStages))
        r.save(to: defaults)
        XCTAssertEqual(r, Records.load(from: defaults))
    }

    func testDailyStageWinsCountOnceAndRollOver() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let zone = TimeZone(secondsFromGMT: 0)!
        let today = Challenge.daily(date, zone: zone)
        let tomorrow = Challenge.daily(date.addingTimeInterval(86400), zone: zone)
        var r = Records()
        for c in today.allStages {
            XCTAssertTrue(r.unlocked(c))
            _ = r.record(run(c, 100 * c.number))
            _ = r.record(run(c))
            XCTAssertTrue(r.completed(c))
        }
        XCTAssertEqual(r.dailyClears, 1)
        XCTAssertEqual(r.clearedStages, 0)
        XCTAssertEqual(r.best(RunPlan(course: today.stage(3))), 300)
        XCTAssertFalse(r.unlocked(tomorrow.stage(2)))
        _ = r.record(run(tomorrow))
        XCTAssertEqual(r.dailyClears, 2)
    }

    func testSteadyHandAllowsRegripButResetsOnLongFreeze() throws {
        let g = make(course: try XCTUnwrap(Challenge.courses.first { $0.id == "steady" }))
        for _ in 0..<90 { g.update(frame) }
        g.lift()
        for _ in 0..<12 { g.update(frame) }
        XCTAssertEqual(g.streakTime, 0.75, accuracy: 0.01)
        for _ in 0..<12 { g.update(frame) }
        XCTAssertEqual(g.streakTime, 0)
        XCTAssertEqual(g.clock, 0.75, accuracy: 0.01)
    }

    func testSwitchbackOnlyCountsTimeOnCorrectSide() throws {
        let g = make(course: try XCTUnwrap(Challenge.courses.first { $0.id == "switch" }))
        let target = try XCTUnwrap(g.targetSide)
        g.drag(-target.midX / Game.Tuning.sensitivity, 0)
        for _ in 0..<100 { g.update(frame) }
        XCTAssertEqual(g.crossings, 0)
        g.lift()
        for _ in 0..<80 { g.update(frame) }
        XCTAssertEqual(g.crossings, 0)
        g.touching = true
        for _ in 0..<25 { g.update(frame) }
        XCTAssertEqual(g.crossings, 1)
        XCTAssertGreaterThan(try XCTUnwrap(g.targetSide).midX, 0)
        XCTAssertEqual(g.events.filter { $0 == .sideReached }.count, 1)
    }

    func testStageCatalogue() {
        let all = Challenge.courses.flatMap(\.allStages)
        XCTAssertEqual(all.count, 33)
        XCTAssertEqual(Set(all.map(\.id)).count, 33)
        XCTAssertEqual(Set(all.map(\.seed)).count, 33)
        for c in all {
            XCTAssertLessThanOrEqual(c.sequence.count, c.mode.limit)
            XCTAssertEqual(Set(c.sequence).count, c.sequence.count)
            XCTAssertEqual(c.next?.number, c.number == 3 ? nil : c.number + 1)
            XCTAssertEqual(c.goal.progress(make(course: c)), 0)
            if let next = c.next { XCTAssertGreaterThan(next.goal.target, c.goal.target) }
        }
    }

    func testEveryCourseHasAWinningRoute() {
        let speeds: [String: CGFloat] = ["up-s2": 415, "up-s3": 415, "close-s2": 260, "close-s3": 300,
                                          "loop": 415, "loop-s3": 380, "rush": 355, "steady-s2": 415,
                                          "steady-s3": 415, "spin-s3": 355, "chain-s3": 260]
        var records = Records()
        for c in Challenge.courses.flatMap(\.allStages) {
            let g = make(course: c)
            let grazing = ["chain", "close"].contains(c.courseID)
            let bot = AutoPilot(topSpeed: speeds[c.id] ?? 480, preferredClearance: grazing ? 7 : 26)
            while !g.isOver && g.clock < 75 {
                bot.drive(g, frame)
                g.update(frame)
                g.events = []
            }
            XCTAssertEqual(g.finish, .cleared, c.title)
            _ = records.record(g.summary)
        }
        XCTAssertTrue(records.badges.contains(.master))
        XCTAssertTrue(records.badges.contains(.allStages))
        XCTAssertEqual(records.clearedStages, 33)
        XCTAssertEqual(records.modesPlayed, 0, "Seeded scores must stay separate from free play")
    }

    func testDailyRotationHasDistinctOfflineObjectives() {
        let utc = TimeZone(secondsFromGMT: 0)!
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let days = (0..<7).map { Challenge.daily(start.addingTimeInterval(86400 * Double($0)), zone: utc) }
        XCTAssertEqual(Set(days.map(\.name)).count, 7)
        for day in days.flatMap(\.allStages) {
            XCTAssertFalse(Challenge.courses.contains { $0.name == day.name })
            XCTAssertTrue(day.sequence.count <= day.mode.limit)
            XCTAssertFalse(day.sequence.contains(.mirror) && day.sequence.contains(.rotate))
        }
    }
}
