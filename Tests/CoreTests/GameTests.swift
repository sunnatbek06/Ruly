import XCTest
@testable import GameCore

final class GameTests: XCTestCase {
    let dt: CGFloat = 1 / 60
    func make(_ seed: UInt64 = 1) -> Game {
        Game(size: CGSize(width: 402, height: 874),
             playArea: CGRect(x: -185, y: -330, width: 370, height: 640), random: SeededRandom(seed: seed))
    }

    func testNothingHappensUntilFirstDrag() {
        let g = make()
        for _ in 0..<300 { g.update(dt) }
        XCTAssertEqual(g.clock, 0); XCTAssertEqual(g.score, 0); XCTAssertTrue(g.obstacles.isEmpty)
    }

    func testDragMovesBallAndStaysInside() {
        let g = make(); g.touching = true
        let x = g.ball.x
        g.drag(10, 0); g.update(dt)
        XCTAssertEqual(g.ball.x, x + 13, accuracy: 0.001)
        g.drag(9999, 9999); g.update(dt)
        XCTAssertEqual(g.ball, CGPoint(x: 185, y: 310))
    }

    func testMirrorOnlyFlipsLeftAndRight() {
        let g = make(); g.touching = true; g.start(.mirror)
        let b = g.ball
        g.drag(10, 10); g.update(dt)
        XCTAssertEqual(g.ball.x, b.x - 13, accuracy: 0.001); XCTAssertEqual(g.ball.y, b.y + 13, accuracy: 0.001)
    }

    func testLiftingFreezesWorldAndDrainsScoreToZeroAtMost() {
        let g = make(); g.touching = true; g.drag(1, 0)
        for _ in 0..<120 { g.update(dt) }
        let clock = g.clock, score = g.score, where0 = g.obstacles.map(\.position)
        XCTAssertFalse(where0.isEmpty)
        g.touching = false
        for _ in 0..<30 { g.update(dt) }
        XCTAssertEqual(g.clock, clock); XCTAssertEqual(g.obstacles.map(\.position), where0)
        XCTAssertLessThan(g.score, score)
        for _ in 0..<600 { g.update(dt) }
        XCTAssertEqual(g.score, 0)
    }

    func testPauseCostsNothing() {
        let g = make(); g.touching = true; g.drag(1, 0)
        for _ in 0..<120 { g.update(dt) }
        let score = g.score
        g.wait()
        for _ in 0..<600 { g.update(dt) }
        XCTAssertEqual(g.score, score)
    }

    func testSoloRulesSwitchEvery15SecondsWithWarning() {
        // Any seed whose bot run lasts long enough will do.
        for seed in 1...200 {
            let g = make(UInt64(seed)); let bot = AutoPilot()
            var started: [(Rule, CGFloat)] = [], warned: [CGFloat] = [], ended: [Rule] = []
            while !g.isOver && g.clock < 78 {
                bot.drive(g, dt); g.update(dt)
                for e in g.events {
                    if case .warned = e { warned.append(g.clock) }
                    if case .started(let r) = e { started.append((r, g.clock)) }
                    if case .ended(let r) = e { ended.append(r) }
                }
                g.events = []
                XCTAssertLessThanOrEqual(g.rules.count, 1)
            }
            guard g.clock >= 78 else { continue }
            XCTAssertEqual(started.count, 5)
            for i in 0..<5 {
                XCTAssertEqual(started[i].1, CGFloat(i + 1) * 15, accuracy: 0.05)
                XCTAssertEqual(warned[i], CGFloat(i + 1) * 15 - 2, accuracy: 0.05)
            }
            XCTAssertEqual(ended, started.dropLast().map { $0.0 })
            XCTAssertEqual(Set(started.map { $0.0 }).count, 5)
            return
        }
        XCTFail("no run lasted 78 seconds")
    }

    func testActiveRulesAreNeverAnnouncedAgain() {
        for seed in 1...40 {
            let g = make(UInt64(seed)); let bot = AutoPilot()
            for r in [Rule.gravity, .double, .ghost, .blackout] { g.start(r) }
            g.events = []
            while !g.isOver && g.clock < 32 {
                bot.drive(g, dt); g.update(dt)
                for case .warned(let r) in g.events { XCTAssertFalse(g.rules.contains(r)) }
                g.events = []
            }
        }
    }

    func testStandingStillKillsOnlyWithTheRule() {
        let g = make(); g.touching = true; g.start(.move); g.drag(1, 0)
        var t: CGFloat = 0
        while !g.isOver && t < 5 { g.update(dt); t += dt }
        XCTAssertTrue(g.isOver); XCTAssertEqual(t, 1.8, accuracy: 0.1)
    }

    func testGhostIsHarmlessWhileArrivingThenHurts() {
        let g = make(); g.touching = true; g.drag(1, 0); g.start(.ghost)
        for _ in 0..<55 { g.update(dt) }
        XCTAssertFalse(g.isOver)
        for _ in 0..<10 { g.update(dt) }
        XCTAssertTrue(g.isOver)
    }

    func testGravityReversesObstacles() {
        let g = make(); g.touching = true; g.start(.gravity); g.drag(1, 0)
        for _ in 0..<40 { g.update(dt) }
        XCTAssertEqual(g.flow, -1)
        for o in g.obstacles { XCTAssertGreaterThan(g.velocity(of: o).dy, 0) }
    }

    func testTriangleDistance() {
        let o = Obstacle(id: 0, kind: .triangle, size: CGSize(width: 40, height: 40), position: .zero, fall: 0)
        XCTAssertEqual(o.distance(to: .zero, pointingDown: true), 0)
        XCTAssertEqual(o.distance(to: CGPoint(x: 0, y: -30), pointingDown: true), 10, accuracy: 0.01)
        XCTAssertEqual(o.distance(to: CGPoint(x: 0, y: 30), pointingDown: true), 10, accuracy: 0.01)
        XCTAssertGreaterThan(o.distance(to: CGPoint(x: 18, y: -18), pointingDown: true), 5)
        XCTAssertEqual(o.distance(to: CGPoint(x: 18, y: -18), pointingDown: false), 0)
    }

    func testRunNames() {
        XCTAssertEqual(Rule.runName(for: [.gravity, .double, .ghost, .blackout]), "Giant Haunted Blackout")
        XCTAssertEqual(Rule.runName(for: []), "Just Warming Up")
        XCTAssertEqual(Rule.runName(for: [.mirror]), "Pure Mirror")
    }

    // MARK: Fairness. A decent computer player should survive each rule most of the time.

    func runs(_ rule: Rule?) -> [CGFloat] {
        var out = [CGFloat](repeating: 0, count: 60)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: 60) { i in
            let g = make(UInt64(i + 1)); let bot = AutoPilot()
            if let rule { g.start(rule) }
            while !g.isOver && g.clock < (rule == nil ? 180 : 14.9) { bot.drive(g, dt); g.update(dt); g.events = [] }
            lock.lock(); out[i] = g.clock; lock.unlock()
        }
        return out
    }

    func testFairnessOfFullRuns() {
        let t = runs(nil).sorted()
        print("FAIR full runs: median \(Int(t[30]))s, best \(Int(t[59]))s, under 15s: \(t.filter { $0 < 15 }.count)/60")
        XCTAssertGreaterThan(t[30], 30)
    }

    func testFairnessOfEachRule() {
        for r in Rule.allCases {
            let ok = runs(r).filter { $0 >= 14.8 }.count
            print("FAIR \(r) alone, first 15s survived: \(ok)/60")
            XCTAssertGreaterThan(ok, 45, "\(r)")
        }
    }
}
