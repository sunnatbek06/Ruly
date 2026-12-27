import XCTest
@testable import GameCore

final class CosmeticTests: XCTestCase {
    private func finish(_ c: Challenge, _ finish: Finish = .cleared, time: Double = 10) -> RunSummary {
        RunSummary(plan: RunPlan(course: c), score: 1100, time: time, closeCalls: 1, rules: Array(c.sequence.prefix(1)),
                   encountered: Set(c.sequence.prefix(1)), finish: finish, goalProgress: nil)
    }

    func testEveryPermanentStageAwardsOneDistinctItem() throws {
        var records = Records()
        let rewards = Cosmetic.permanent
        XCTAssertEqual(rewards.count, 33)
        XCTAssertEqual(Set(rewards.map(\.id)).count, 33)
        XCTAssertEqual(Set(rewards.map(\.name)).count, 33)
        XCTAssertEqual(rewards.filter { $0.kind == .ball }.count, 17)
        XCTAssertEqual(rewards.filter { $0.kind == .trail }.count, 16)
        XCTAssertTrue(rewards.allSatisfy { !records.owns($0) })
        for stage in Challenge.courses.flatMap(\.allStages) {
            let item = try XCTUnwrap(Cosmetic.reward(for: stage))
            XCTAssertTrue(records.unlocked(stage))
            XCTAssertFalse(records.owns(item))
            XCTAssertEqual(records.record(finish(stage)).newReward, item)
            XCTAssertTrue(records.owns(item))
            XCTAssertNil(records.record(finish(stage)).newReward)
            records.equip(item)
            XCTAssertEqual(records.equipped(item.kind), item)
        }
        XCTAssertEqual(records.clearedStages, 33)
        XCTAssertEqual(records.inventory().filter(records.owns).count, 35)
        XCTAssertTrue(records.badges.contains(.allStages))
    }

    func testFailureAbandonmentAndFreePlayNeverUnlock() throws {
        var records = Records()
        let stage = Challenge.courses[0]
        let prize = try XCTUnwrap(Cosmetic.reward(for: stage))
        for reason: Finish in [.retired, .ghost, .still, .obstacle(.block)] {
            XCTAssertNil(records.record(finish(stage, reason)).newReward)
        }
        XCTAssertNil(records.record(finish(stage, time: 0)).newReward)
        let free = RunSummary(plan: RunPlan(), score: 50000, time: 62, closeCalls: 12, rules: [],
                              encountered: [], finish: .retired, goalProgress: nil)
        XCTAssertNil(records.record(free).newReward)
        records.equip(prize)
        XCTAssertEqual(records.equipped(.ball), .originalBall)
        XCTAssertEqual(records.equipped(.trail), .originalTrail)
        XCTAssertEqual(records.inventory().filter(records.owns).count, 2)
    }

    func testLegacyClearsAndIndependentLoadoutPersist() throws {
        let key = "skin-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        let first = Challenge.courses[0], second = first.stage(2)
        var old = Records()
        _ = old.record(finish(first))
        _ = old.record(finish(second))
        old.save(to: defaults)
        let raw = try XCTUnwrap(defaults.data(forKey: "omr.progress.1"))
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        XCTAssertNil(saved["ballID"])
        XCTAssertNil(saved["trailID"])
        var loaded = Records.load(from: defaults)
        let ball = try XCTUnwrap(Cosmetic.reward(for: first))
        let trail = try XCTUnwrap(Cosmetic.reward(for: second))
        XCTAssertTrue(loaded.owns(ball))
        XCTAssertTrue(loaded.owns(trail))
        XCTAssertNil(loaded.record(finish(first)).newReward)
        loaded.equip(ball)
        loaded.equip(trail)
        loaded.save(to: defaults)
        var restored = Records.load(from: defaults)
        XCTAssertEqual(restored.equipped(.ball), ball)
        XCTAssertEqual(restored.equipped(.trail), trail)
        restored.equip(.originalBall)
        XCTAssertEqual(restored.equipped(.ball), .originalBall)
        XCTAssertEqual(restored.equipped(.trail), trail)
        restored.equip(.originalTrail)
        XCTAssertEqual(restored.equipped(.trail), .originalTrail)
        XCTAssertEqual(restored.clearedStages, 2)
        XCTAssertEqual(restored.best(RunPlan(course: first)), 1100)
    }

    func testDailyCourseAndRewardStayFixedForEntireLocalDate() throws {
        for offset in [-10, 0, 9, 14] {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: offset * 3600))
            let midnight = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 27)))
            let c = Challenge.daily(midnight, zone: cal.timeZone)
            let late = Challenge.daily(midnight.addingTimeInterval(86399), zone: cal.timeZone)
            XCTAssertEqual(c, late)
            XCTAssertEqual(c.id, "day-20261227")
            XCTAssertEqual(Cosmetic.reward(for: c), Cosmetic.fromStageID(c.id))
            XCTAssertNotEqual(c.id, Challenge.daily(midnight.addingTimeInterval(86400), zone: cal.timeZone).id)
        }
    }

    func testDailyEditionsSurviveDateChangeAndOldSaves() throws {
        let key = "daily-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        let zone = try XCTUnwrap(TimeZone(secondsFromGMT: -36000))
        let source = Challenge.daily(day, zone: zone)
        var records = Records()
        for c in source.allStages {
            let reward = try XCTUnwrap(records.record(finish(c)).newReward)
            XCTAssertEqual(Cosmetic.fromStageID(reward.id), reward)
            XCTAssertNil(records.record(finish(c)).newReward)
            records.equip(reward)
        }
        records.save(to: defaults)
        let restored = Records.load(from: defaults)
        let inventory = restored.inventory(on: day.addingTimeInterval(8 * 86400))
        XCTAssertEqual(inventory.filter(\.isDaily).count, 6)
        XCTAssertEqual(Set(inventory.map(\.id)).count, inventory.count)
        XCTAssertEqual(restored.equipped(.ball).source, source.stage(3))
        XCTAssertEqual(restored.equipped(.trail).source, source)
        XCTAssertEqual(restored.dailyClears, 1)
        XCTAssertEqual(restored.clearedStages, 0)
        XCTAssertEqual(inventory.filter(restored.owns).count, 5)
        XCTAssertNil(Cosmetic.fromStageID("day-20250231"))
        XCTAssertNil(Cosmetic.fromStageID("day-20000101-s5"))
    }
}
