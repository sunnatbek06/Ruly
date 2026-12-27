import CoreGraphics
import Foundation

struct Obstacle {
    enum Kind { case block, bar, triangle, gate }

    let id: Int
    let kind: Kind
    let size: CGSize
    /// Position in the world, which can turn. The ball lives on the screen, which can't.
    var position: CGPoint
    /// How fast it falls. Reversed gravity flips the direction, not this number.
    let fall: CGFloat
    /// Sideways movement added by the bounce rule.
    var drift = CGVector.zero
    var age: CGFloat = 0
    var grazed = false

    /// Distance from a point (relative to the centre) to the shape's edge. 0 means inside.
    func distance(to p: CGPoint, pointingDown: Bool) -> CGFloat {
        let w = size.width / 2, h = size.height / 2
        guard kind == .triangle else {
            return hypot(max(0, abs(p.x) - w), max(0, abs(p.y) - h))
        }
        let q = CGPoint(x: abs(p.x), y: pointingDown ? -p.y : p.y)
        // By symmetry only the right half matters: tip (0,h), corner (w,-h).
        let edge = CGVector(dx: w, dy: -2 * h)
        let outside = (q.x * -edge.dy + (q.y - h) * edge.dx) / hypot(edge.dx, edge.dy)
        if outside <= 0 && q.y >= -h { return 0 }
        let t = min(1, max(0, (q.x * edge.dx + (q.y - h) * edge.dy) / (edge.dx * edge.dx + edge.dy * edge.dy)))
        let toSide = hypot(q.x - edge.dx * t, q.y - h - edge.dy * t)
        let toBase = hypot(max(0, q.x - w), q.y + h)
        return min(toSide, toBase)
    }
}
