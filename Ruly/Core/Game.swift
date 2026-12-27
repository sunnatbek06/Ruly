import CoreGraphics
import Foundation

/// All the rules of the game, with no drawing. Origin is the screen centre, y points up.
final class Game {
    enum Event: Equatable {
        case warned(Rule), started(Rule), ended(Rule), nearMiss(CGPoint), sideReached, bumped, died, cleared
    }

    enum Tuning {
        static let warning: CGFloat = 2
        static let ballRadius: CGFloat = 10.5
        static let hitScale: CGFloat = 0.82
        static let sensitivity: CGFloat = 1.3
        static let scorePerSecond: CGFloat = 60
        static let freezeGrace: CGFloat = 0.15
        static let ghostDelay: CGFloat = 2.2
        static let ghostArrival: CGFloat = 1
        static let stillLimit: CGFloat = 1.8
        static let turnSpeed: CGFloat = 0.28
    }

    private(set) var size: CGSize
    private(set) var playArea: CGRect
    private(set) var ball: CGPoint
    private(set) var ballScale: CGFloat = 1
    private(set) var obstacles: [Obstacle] = []
    private var cycle: RuleCycle
    var rules: [Rule] { cycle.active }
    var encountered: Set<Rule> { cycle.seen }
    var upcomingPhase: String { cycle.announcement }
    private(set) var warning: (rule: Rule, left: CGFloat)?
    private(set) var clock: CGFloat = 0
    private(set) var score: CGFloat = 0
    private(set) var isOver = false
    /// True before the first drag and after a pause: nothing moves and nothing is lost.
    private(set) var isWaiting = true
    /// 1 = falling, -1 = rising, passing smoothly through 0 as gravity turns.
    private(set) var flow: CGFloat = 1
    private(set) var angle: CGFloat = 0
    /// 0 = safe, 1 = the ring has closed.
    private(set) var stillness: CGFloat = 0
    private(set) var frozenFor: CGFloat = 0
    var touching = false
    var events: [Event] = []

    private var random: SeededRandom
    let plan: RunPlan
    private var nextRuleAt: CGFloat
    private(set) var nearMisses = 0
    private(set) var streakTime: CGFloat = 0
    private(set) var combo = 0
    private(set) var comboLeft: CGFloat = 0
    private(set) var crossings = 0
    private(set) var sideTime: CGFloat = 0
    var targetSide: CGRect? {
        guard case .crossings = plan.challenge?.goal else { return nil }
        let width = playArea.width * 0.22
        return CGRect(x: crossings.isMultiple(of: 2) ? playArea.minX : playArea.maxX - width,
                      y: playArea.minY, width: width, height: playArea.height)
    }

    private(set) var finish: Finish?
    private(set) var protection: CGFloat = 0
    private var motionSamples: [(time: CGFloat, distance: CGFloat)] = []
    private var motionOrigin = CGPoint.zero
    private var pendingDrag = CGVector.zero
    private var trail: [(time: CGFloat, point: CGPoint)] = []
    private var ghostSince: CGFloat = 0
    private(set) var anchor = CGPoint.zero
    private var spawnIn: CGFloat = 0.3
    private var gateIn: CGFloat = 9
    private var nextID = 0

    init(size: CGSize, playArea: CGRect, random: SeededRandom? = nil, plan: RunPlan = RunPlan()) {
        self.size = size
        self.playArea = playArea
        self.plan = plan
        self.random = random ?? SeededRandom(seed: plan.seed)
        cycle = RuleCycle(plan)
        nextRuleAt = plan.interval
        ball = CGPoint(x: 0, y: playArea.minY + playArea.height * 0.3)
        trail = [(0, ball)]
        motionOrigin = ball
        if let first = plan.challenge?.sequence.first { start(first) }
    }

    var summary: RunSummary {
        RunSummary(plan: plan, score: Int(score), time: (Double(clock) * 1_000_000).rounded() / 1_000_000, closeCalls: nearMisses,
                   rules: rules, encountered: encountered, finish: finish ?? .retired,
                   goalProgress: plan.challenge?.goal.label(self))
    }

    var isFrozen: Bool { !isOver && !isWaiting && !touching }
    var ballRadius: CGFloat { Tuning.ballRadius * ballScale }
    var pointingDown: Bool { flow >= 0 }
    var isTurned: Bool { rules.contains(.rotate) || angle != 0 }
    var difficulty: CGFloat {
        guard plan.challenge == nil else { return min(1, clock / 100) }
        return min(1, clock / plan.mode.rampDuration)
    }
    func has(_ rule: Rule) -> Bool { rules.contains(rule) }

    /// Centre to corner: the turning world has to cover this in every direction.
    private var reach: CGFloat { hypot(size.width, size.height) / 2 }

    func resize(_ size: CGSize, playArea: CGRect) {
        self.size = size
        self.playArea = playArea
        ball = clamped(ball)
    }

    func drag(_ dx: CGFloat, _ dy: CGFloat) {
        guard !isOver else { return }
        if isWaiting {
            isWaiting = false
            anchor = ball
        }
        pendingDrag.dx += dx * Tuning.sensitivity * (has(.mirror) ? -1 : 1)
        pendingDrag.dy += dy * Tuning.sensitivity
    }

    func lift(cancelled: Bool = false) {
        touching = false
        if cancelled { pendingDrag = .zero }
        // Commit the last touch segment even if the finger left between frames.
        if !isWaiting && !isOver { commitLift() }
    }

    private func commitLift() {
        guard pendingDrag != .zero else { return }
        let oldGhost = ghost
        let from = ball
        applyDrag()
        trail[trail.count - 1] = (clock, ball)
        checkHits(from: from, oldGhost: oldGhost)
        checkGoal()
    }

    private func applyDrag() {
        ball = clamped(CGPoint(x: ball.x + pendingDrag.dx, y: ball.y + pendingDrag.dy))
        pendingDrag = .zero
    }

    func wait() { isWaiting = true; touching = false; pendingDrag = .zero }

    // MARK: Ghost

    func ballPosition(secondsAgo: CGFloat) -> CGPoint {
        let t = clock - secondsAgo
        guard let first = trail.first, t > first.time else { return trail.first?.point ?? ball }
        var low = 0, high = trail.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if trail[mid].time <= t { low = mid } else { high = mid - 1 }
        }
        guard low + 1 < trail.count else { return trail[low].point }
        let a = trail[low], b = trail[low + 1]
        let f = b.time > a.time ? (t - a.time) / (b.time - a.time) : 0
        return CGPoint(x: a.point.x + (b.point.x - a.point.x) * f, y: a.point.y + (b.point.y - a.point.y) * f)
    }

    /// 0 while absent, rising to 1. It can only hurt once it has fully arrived.
    var ghostPresence: CGFloat {
        has(.ghost) ? min(1, (clock - ghostSince) / Tuning.ghostArrival) : 0
    }
    var ghost: CGPoint { ballPosition(secondsAgo: Tuning.ghostDelay) }

    // MARK: Screen and world

    func onScreen(_ p: CGPoint) -> CGPoint { Self.turn(p, by: angle) }
    func inWorld(_ p: CGPoint) -> CGPoint { Self.turn(p, by: -angle) }
    static func turn(_ p: CGPoint, by a: CGFloat) -> CGPoint {
        a == 0 ? p : CGPoint(x: p.x * cos(a) - p.y * sin(a), y: p.x * sin(a) + p.y * cos(a))
    }
    private func clamped(_ p: CGPoint) -> CGPoint {
        let xLimit = max(0, size.width / 2 - ballRadius - 2)
        let x = min(min(playArea.maxX, xLimit), max(max(playArea.minX, -xLimit), p.x))
        let inset = max(0, ballRadius - Tuning.ballRadius)
        return CGPoint(x: x, y: min(playArea.maxY - inset, max(playArea.minY + inset, p.y)))
    }

    func velocity(of o: Obstacle) -> CGVector {
        CGVector(dx: o.drift.dx, dy: o.drift.dy - o.fall * flow)
    }

    // MARK: Step

    func update(_ dt: CGFloat) {
        guard !isOver, !isWaiting else { return }
        guard touching else {
            commitLift()
            guard !isOver else { return }
            frozenFor += dt
            let charged = max(0, min(dt, frozenFor - Tuning.freezeGrace))
            if charged > 0 { streakTime = 0 }
            score = max(0, score - plan.mode.freezeRate * charged)
            return
        }
        frozenFor = 0
        let previousGhost = ghostPresence == 1 ? ghost : nil
        protection = max(0, protection - dt)
        clock += dt
        streakTime += dt
        if comboLeft > 0 {
            comboLeft = max(0, comboLeft - dt)
            if comboLeft == 0 { combo = 0 }
        }
        score += (Tuning.scorePerSecond + 8 * CGFloat(rules.count)) * dt

        updateRules()
        flow = approach(flow, has(.gravity) ? -1 : 1, 4 * dt)
        ballScale = approach(ballScale, has(.double) ? 2 : 1, 4 * dt)
        if has(.rotate) {
            angle += Tuning.turnSpeed * dt
        }
        moveObstacles(dt)
        spawn(dt)

        let from = ball
        applyDrag()
        trail.append((clock, ball))
        if trail.count > 600 { trail.removeFirst(trail.count - 480) }

        checkHits(from: from, oldGhost: previousGhost)
        checkStillness(dt)
        if !isOver, let side = targetSide {
            sideTime = ball.x >= side.minX && ball.x <= side.maxX ? sideTime + dt : 0
            if sideTime >= 1 {
                crossings += 1
                sideTime = 0
                events.append(.sideReached)
            }
        }
        checkGoal()
    }

    private func updateRules() {
        // No warning for a rule that would arrive on or after the finish line.
        if let end = plan.deadline, nextRuleAt >= end { return }
        if warning == nil, clock + 0.000001 >= nextRuleAt - Tuning.warning {
            let incoming = cycle.draw()
            warning = (incoming, Tuning.warning)
            events.append(.warned(incoming))
        }
        guard let w = warning else { return }
        warning = (w.rule, nextRuleAt - clock)
        if clock + 0.000001 >= nextRuleAt {
            warning = nil
            nextRuleAt += plan.interval
            start(w.rule)
        }
    }

    private func retire(_ old: Rule) {
        switch old {
        case .double: ballScale = 1
        case .move:
            stillness = 0
            motionSamples.removeAll(keepingCapacity: true)
        case .gravity:
            flow = 1
            // Reflected drift is relative to gravity, so restore downward motion.
            for i in obstacles.indices { obstacles[i].drift.dy = 0 }
        case .bounce:
            for i in obstacles.indices { obstacles[i].drift = .zero }
        case .rotate:
            // Preserve visible centers as the grid resets. A rotated gate cannot
            // safely become a horizontal wall through the player's position.
            obstacles.removeAll { $0.kind == .gate }
            for i in obstacles.indices {
                let p = onScreen(obstacles[i].position)
                obstacles[i].position = p
                obstacles[i].drift.dy = 0
            }
            angle = 0
        default: break
        }
        if old == .rotate || old == .gravity {
            // Reorienting a bar or triangle must never turn a safe dodge into a hit.
            let p = inWorld(ball), radius = ballRadius, down = pointingDown
            obstacles.removeAll { o in
                let local = CGPoint(x: p.x - o.position.x, y: p.y - o.position.y)
                return o.distance(to: local, pointingDown: down) < radius + 3
            }
        }
        events.append(.ended(old))
    }

    func start(_ rule: Rule) {
        guard !has(rule) else { return }
        if let old = cycle.activate(rule) { retire(old) }
        switch rule {
        case .ghost: ghostSince = clock
        case .move:
            anchor = ball; stillness = 0; motionOrigin = ball; motionSamples.removeAll()
        case .bounce:
            for i in obstacles.indices where obstacles[i].kind != .gate { obstacles[i].drift.dx = randomDrift() }
        default: break
        }
        events.append(.started(rule))
    }


    private func moveObstacles(_ dt: CGFloat) {
        let bouncing = has(.bounce)
        let wall = size.width / 2
        for i in obstacles.indices {
            obstacles[i].age += dt
            if obstacles[i].kind != .gate {
                if bouncing {
                    // Bounce off the walls you can see, even while the world is turning.
                    let o = obstacles[i]
                    let p = onScreen(o.position)
                    let v = velocity(of: o)
                    var s = Self.turn(CGPoint(x: v.dx, y: v.dy), by: angle)
                    if abs(p.x) > wall - o.size.width / 2, p.x * s.x > 0 {
                        s.x = -s.x
                        let back = Self.turn(s, by: -angle)
                        obstacles[i].drift = CGVector(dx: back.x, dy: back.y + o.fall * flow)
                    }
                }
            }
            let v = velocity(of: obstacles[i])
            obstacles[i].position.x += v.dx * dt
            obstacles[i].position.y += v.dy * dt
        }
        let edge = (isTurned ? reach : size.height / 2) + 60
        obstacles.removeAll { o in
            if o.age > 14 && o.kind != .gate { return true }
            return flow > 0 ? o.position.y < -edge : o.position.y > edge
        }
    }

    /// Old obstacles that never found the exit fade away, harmlessly.
    func opacity(of o: Obstacle) -> CGFloat {
        o.kind == .gate ? 1 : min(1, max(0, (14 - o.age) / 0.6))
    }

    private func randomDrift() -> CGFloat {
        CGFloat.random(in: 55...125, using: &random) * (Bool.random(using: &random) ? 1 : -1)
    }

    private func spawn(_ dt: CGFloat) {
        spawnIn -= dt
        gateIn -= dt
        guard abs(flow) == 1 else { return }
        let half = isTurned ? reach : size.width / 2
        let top = ((isTurned ? reach : size.height / 2) + 40) * flow
        let speed = (135 + 85 * difficulty) * plan.mode.speed

        // Walls with a gap: only when the gap can be seen in time.
        let gatesFair = !isTurned && !has(.blackout) && warning?.rule != .rotate && warning?.rule != .blackout
        if gateIn <= 0 {
            gateIn = .random(in: 8...12, using: &random)
            if gatesFair {
                let gap: CGFloat = has(.double) || warning?.rule == .double ? 118 : 92
                let limit = half - gap / 2 - 24
                let centre = CGFloat.random(in: -limit...limit, using: &random)
                let length = reach * 2
                for side: CGFloat in [-1, 1] {
                    add(.gate, CGSize(width: length, height: 32),
                        CGPoint(x: centre + side * (gap + length) / 2, y: top), fall: speed)
                }
                spawnIn = max(spawnIn, 0.8)
                return
            }
        }
        guard spawnIn <= 0, gateIn > 0.6 || !gatesFair else { return }
        let crowd = half / (size.width / 2)
        spawnIn = plan.mode.spacing * (0.74 - 0.27 * difficulty) / crowd * .random(in: 0.8...1.2, using: &random)

        let shapes: [(Obstacle.Kind, CGSize)] = [
            (.block, CGSize(width: 38, height: 38)), (.block, CGSize(width: 44, height: 44)),
            (.bar, CGSize(width: 78, height: 30)), (.bar, CGSize(width: 100, height: 31)),
            (.triangle, CGSize(width: 42, height: 38)),
        ]
        let (kind, box) = shapes.randomElement(using: &random)!
        let limit = half - box.width / 2 - 4
        for attempt in 0..<8 {
            // Now and then aim at the player, so no spot is safe forever.
            let aimed = attempt == 0 && Int.random(in: 0..<4, using: &random) == 0
            let x = aimed ? min(limit, max(-limit, inWorld(ball).x)) : .random(in: -limit...limit, using: &random)
            let crowded = obstacles.contains {
                abs($0.position.y - top) < 90 && abs($0.position.x - x) < ($0.size.width + box.width) / 2 + 48
            }
            if crowded { continue }
            add(kind, box, CGPoint(x: x, y: top), fall: speed * .random(in: 0.88...1.15, using: &random))
            if has(.bounce) { obstacles[obstacles.count - 1].drift.dx = randomDrift() }
            return
        }
    }

    private func add(_ kind: Obstacle.Kind, _ box: CGSize, _ p: CGPoint, fall: CGFloat) {
        obstacles.append(Obstacle(id: nextID, kind: kind, size: box, position: p, fall: fall))
        nextID += 1
    }

    // Solve the first contact between two moving circles in relative coordinates.
    static func contact(from a: CGPoint, to b: CGPoint, ghostFrom c: CGPoint,
                        ghostTo d: CGPoint, diameter: CGFloat) -> CGFloat? {
        let x = a.x - c.x, y = a.y - c.y
        let dx = (b.x - d.x) - x, dy = (b.y - d.y) - y
        let offset = x * x + y * y - diameter * diameter
        if offset <= 0 { return 0 }
        let speed = dx * dx + dy * dy
        let dot = x * dx + y * dy
        let disc = dot * dot - speed * offset
        guard speed > 0, dot < 0, disc >= 0 else { return nil }
        let t = (-dot - sqrt(disc)) / speed
        return t <= 1 ? t : nil
    }

    private func checkHits(from: CGPoint, oldGhost: CGPoint?) {
        guard protection == 0 else { return }
        let steps = max(1, Int((hypot(ball.x - from.x, ball.y - from.y) / 5).rounded(.up)))
        let hit = ballRadius * (plan.mode == .hardcore ? 0.96 : Tuning.hitScale)
        var ghostHit: CGFloat?
        if ghostPresence == 1 {
            let q = ghost
            if let oldGhost {
                ghostHit = Self.contact(from: from, to: ball, ghostFrom: oldGhost, ghostTo: q, diameter: 2 * hit)
            } else if hypot(q.x - ball.x, q.y - ball.y) <= 2 * hit {
                ghostHit = 1
            }
        }
        func point(_ f: CGFloat) -> CGPoint {
            CGPoint(x: from.x + (ball.x - from.x) * f, y: from.y + (ball.y - from.y) * f)
        }
        for n in 1...steps {
            let f = CGFloat(n) / CGFloat(steps)
            if let t = ghostHit, t <= f { return collide(.ghost, at: point(t)) }
            let p = point(f), w = inWorld(p)
            for i in obstacles.indices where opacity(of: obstacles[i]) == 1 {
                let o = obstacles[i]
                let d = o.distance(to: CGPoint(x: w.x - o.position.x, y: w.y - o.position.y), pointingDown: pointingDown)
                if d < hit { return collide(.obstacle(o.kind), at: p) }
                if d < ballRadius + 9, !o.grazed {
                    obstacles[i].grazed = true
                    nearMisses += 1
                    combo += 1
                    comboLeft = 6
                    events.append(.nearMiss(p))
                }
            }
        }
    }

    private func checkStillness(_ dt: CGFloat) {
        guard has(.move), !isOver else { stillness = 0; return }
        // Measure recent travel, ignoring sub-finger jitter. A tight circle counts.
        let d = hypot(ball.x - motionOrigin.x, ball.y - motionOrigin.y)
        if d >= 2.5 {
            motionSamples.append((clock, d))
            motionOrigin = ball
        }
        motionSamples.removeAll { clock - $0.time > 0.7 }
        if motionSamples.reduce(CGFloat(0), { $0 + $1.distance }) >= 5 {
            anchor = ball
            motionSamples.removeAll(keepingCapacity: true)
            stillness = 0
        } else {
            stillness = min(1, stillness + dt / Tuning.stillLimit)
            if stillness >= 1 { collide(.still, at: ball) }
        }
    }

    private func collide(_ reason: Finish, at p: CGPoint) {
        guard !isOver else { return }
        if plan.mode == .zen {
            protection = 1.5
            score = max(0, score - 120)
            events.append(.bumped)
            return
        }
        ball = p
        isOver = true
        finish = reason
        events.append(.died)
    }

    private func checkGoal() {
        guard !isOver, let goal = plan.challenge?.goal, goal.progress(self) >= goal.target else { return }
        isOver = true
        finish = .cleared
        events.append(.cleared)
    }

    private func approach(_ v: CGFloat, _ target: CGFloat, _ step: CGFloat) -> CGFloat {
        v < target ? min(target, v + step) : max(target, v - step)
    }
}
