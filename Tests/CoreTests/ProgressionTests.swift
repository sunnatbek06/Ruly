import XCTest
@testable import GameCore

final class ProgressionTests: XCTestCase {
    func testSoloDeckThenFourDistinctPairsAndTriosBeforeFinalTier() {
        for mode in Mode.allCases {
            for seed in 0..<50 {
                var cycle = RuleCycle(RunPlan(mode: mode, seed: UInt64(seed)))
                var sets = Set<Set<Rule>>()
                let count = mode.pool.count
                for i in 0..<48 {
                    let prior = cycle.active
                    let rule = cycle.draw()
                    let size = min(mode.limit, i < count ? 1 : i < count+4 ? 2 : i < count+8 ? 3 : 4)
                    XCTAssertFalse(prior.contains(rule))
                    if i < count { XCTAssertFalse(cycle.seen.contains(rule)) }
                    else { XCTAssertEqual(cycle.seen, Set(mode.pool)) }
                    let old = cycle.activate(rule)
                    XCTAssertEqual(old, prior.count == size ? prior.first : nil)
                    XCTAssertEqual(cycle.active, Array(prior.suffix(size - 1)) + [rule])
                    let active = Set(cycle.active)
                    XCTAssertEqual(active.count, size)
                    XCTAssertFalse(active.isSuperset(of: [.mirror, .rotate]))
                    if i < count + 4 || (mode.limit > 2 && i < count + 8) {
                        XCTAssertTrue(sets.insert(active).inserted)
                    }
                }
            }
        }
    }

    func make(_ plan: RunPlan) -> Game {
        Game(size: CGSize(width: 402, height: 874),
             playArea: CGRect(x: -185, y: -330, width: 370, height: 640), plan: plan)
    }

    func testChallengesIntroduceTheirRulesIndividuallyInOrder() {
        let week = (0..<7).map { day in
            Challenge.daily(Date(timeIntervalSince1970: Double(day * 86400)), zone: .gmt)
        }
        for c in (Challenge.courses + week).flatMap(\.allStages) {
            let plan = RunPlan(course: c)
            var cycle = RuleCycle(plan)
            XCTAssertEqual(make(plan).rules, Array(c.sequence.prefix(1)))
            for expected in c.sequence {
                let next = cycle.draw()
                XCTAssertEqual(next, expected)
                cycle.activate(next)
                XCTAssertEqual(cycle.active, [expected])
            }
        }
    }

    func testFreezeDuringWarningHoldsOutgoingRuleUntilTransition() {
        let game = make(RunPlan(mode: .zen, seed: 20))
        game.touching = true
        game.drag(1, 0)
        func advance(_ seconds: Int) {
            for _ in 0..<(seconds * 60) { game.update(1/60) }
        }
        advance(39)
        let old = game.rules
        let next = game.warning?.rule
        XCTAssertEqual(old.count, 1)
        XCTAssertNotNil(next)
        game.touching = false
        advance(5)
        XCTAssertEqual(game.rules, old)
        XCTAssertEqual(game.warning?.left ?? 0, 1, accuracy: 0.00001)
        game.touching = true
        game.drag(1, 0)
        advance(1)
        XCTAssertEqual(game.rules, [next].compactMap { $0 })
        XCTAssertNil(game.warning)
        advance(79)
        XCTAssertEqual(game.encountered, Set(Mode.zen.pool))
        XCTAssertEqual(game.rules.count, 1)
        advance(1)
        XCTAssertEqual(game.rules.count, 2)
    }

    func testOldEffectsEndImmediately() {
        let g = make(RunPlan(mode: .zen, seed: 22))
        g.touching = true
        g.drag(1, 0)
        let radius = g.ballRadius
        func run(_ rule: Rule) {
            g.start(rule)
            for _ in 0..<60 { g.update(1/60) }
        }
        run(.double)
        XCTAssertGreaterThan(g.ballRadius, radius)
        run(.gravity)
        XCTAssertEqual(g.ballRadius, radius)
        XCTAssertLessThan(g.flow, 0)
        run(.rotate)
        XCTAssertEqual(g.flow, 1)
        XCTAssertNotEqual(g.angle, 0)
        run(.bounce)
        XCTAssertEqual(g.angle, 0)
        XCTAssertTrue(g.obstacles.contains { $0.drift.dx != 0 })
        run(.ghost)
        XCTAssertTrue(g.obstacles.allSatisfy { $0.drift == .zero })
        XCTAssertGreaterThan(g.ghostPresence, 0)
        let classic = make(RunPlan(mode: .classic, seed: 22))
        classic.touching = true
        classic.drag(1, 0)
        classic.start(.ghost)
        classic.update(1/60)
        XCTAssertGreaterThan(classic.ghostPresence, 0)
        classic.start(.mirror)
        XCTAssertEqual(classic.ghostPresence, 0)
    }
}
