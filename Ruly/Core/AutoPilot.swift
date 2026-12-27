#if DEBUG
import CoreGraphics
import Foundation

/// A simple computer player. Used to check that runs are fair, and to demo the game in the simulator.
struct AutoPilot {
    var topSpeed: CGFloat = 480
    var preferredClearance: CGFloat = 26

    func drive(_ g: Game, _ dt: CGFloat) {
        g.touching = true
        var best = (value: -CGFloat.infinity, move: CGVector.zero)
        let home = CGPoint(x: g.targetSide?.midX ?? 0, y: g.playArea.midY - g.playArea.height * 0.1 * g.flow)
        for i in 0..<33 {
            let a = CGFloat(i) / 16 * 2 * .pi
            let speed = i == 32 ? 0 : (i < 16 ? topSpeed : topSpeed * 0.4)
            let v = CGVector(dx: cos(a) * speed, dy: sin(a) * speed)
            var clearance: CGFloat = 60
            for step in 1...9 {
                let t = CGFloat(step) * 0.08
                let travel = min(t, 0.32)
                let p = CGPoint(x: min(g.playArea.maxX, max(g.playArea.minX, g.ball.x + v.dx * travel)),
                                y: min(g.playArea.maxY, max(g.playArea.minY, g.ball.y + v.dy * travel)))
                let w = g.inWorld(p)
                for o in g.obstacles {
                    let ov = g.velocity(of: o)
                    let d = o.distance(to: CGPoint(x: w.x - o.position.x - ov.dx * t, y: w.y - o.position.y - ov.dy * t),
                                       pointingDown: g.pointingDown) - g.ballRadius
                    clearance = min(clearance, d + t * 12)
                }
                if g.has(.ghost) {
                    let q = g.ballPosition(secondsAgo: max(0, Game.Tuning.ghostDelay - t))
                    clearance = min(clearance, hypot(q.x - p.x, q.y - p.y) - 2 * g.ballRadius)
                }
            }
            let end = CGPoint(x: g.ball.x + v.dx * 0.32, y: g.ball.y + v.dy * 0.32)
            var value = min(clearance, preferredClearance) * 10 - hypot(end.x - home.x, end.y - home.y) * 0.12
            if g.has(.ghost), speed > 0 { value += 25 }
            if g.has(.move) { value += min(180, hypot(end.x - g.anchor.x, end.y - g.anchor.y)) * (0.5 + 4 * g.stillness) }
            if value > best.value { best = (value, v) }
        }
        let k = dt / Game.Tuning.sensitivity
        g.drag(best.move.dx * k * (g.has(.mirror) ? -1 : 1), best.move.dy * k)
    }
}
#endif
