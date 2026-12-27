import SpriteKit
import UIKit

/// Precompute the trail's appearance once per run. Positions still come from the
/// player's actual path, and are never used for collisions or ghost playback.
struct TrailMark {
    enum Shape { case dot, chevron, paw, square, ring, star, diamond, flower }
    let shape: Shape
    let color: UIColor
    let lag: CGFloat       // fraction of the trail duration
    let diameter: CGFloat  // measured in player radii
    let offset: CGFloat    // perpendicular to the direction of travel
    let rotation: CGFloat
    let opacity: CGFloat

    static let capacity = 44
    static func marks(_ item: Cosmetic) -> [TrailMark] {
        guard case .trail(let style) = item.design else { return [] }
        let start = Palette.hex(item.primary), end = Palette.hex(item.secondary)
        let spectrum = [Palette.pink, Palette.orange, Palette.ball, Palette.green, Palette.cyan, Palette.moon]
        var count = capacity
        switch style {
        case .jets, .stars, .diamonds, .rings: count = 8
        case .paws, .flowers: count = 6
        case .confetti, .pixels, .embers: count = 19
        default: break
        }
        return (0..<count).map { i in
            let u = CGFloat(i+1) / CGFloat(count+1)
            let size = 1 - u * 0.68
            let sign: CGFloat = i.isMultiple(of: 2) ? 1 : -1
            var tint = i.isMultiple(of: 2) ? start : end
            var shape = Shape.dot, diameter = size, offset: CGFloat = 0, rotation: CGFloat = 0
            var alpha = 0.96 * size
            switch style {
            case .classic:
                diameter = 1.75 * (1-u)
                alpha = 0.16 * (1-u)
            case .jets:
                shape = .chevron
                diameter = size * 1.42
            case .paws:
                shape = .paw
                rotation = .pi / 2 + sign * 0.25
                offset = sign * 0.31
                diameter = size * 1.66
            case .confetti, .pixels, .embers:
                shape = style == .embers ? .diamond : .square
                diameter = (i % 3 == 0 ? 0.85 : 0.56) * size
                offset = sin(CGFloat(i)*2.34) * (0.39 + u * 0.78)
                if style == .confetti {
                    tint = [start, Palette.ball, end, Palette.moon][i % 4]
                    rotation = CGFloat(i) * 0.63
                }
                if style == .embers { offset += u * 0.8 }
            case .rings:
                shape = .ring
                diameter = (1.6 - u * 0.52)
            case .stars, .diamonds, .flowers:
                shape = style == .flowers ? .flower : (style == .stars ? .star : .diamond)
                rotation = style == .diamonds ? 0 : CGFloat(i) * 0.45
                diameter = size * (style == .flowers ? 1.66 : 1.36)
                offset = sign * 0.27
            case .aurora, .twins, .helix:
                let separation = style == .twins ? 0.48 : sin(u * .pi * (style == .helix ? 3 : 1.5)) * 0.72
                offset = sign * separation * size
                diameter = (style == .aurora ? 1.12 : 0.7) * size
                alpha = size * (style == .aurora ? 0.45 : 0.82)
            case .lightning, .pulse:
                let wave = sin(6 * CGFloat.pi * u)
                offset = style == .pulse ? (u > 0.32 && u < 0.67 ? wave * 0.85 : 0)
                    : (2 / .pi) * asin(sin(9 * CGFloat.pi * u)) * 0.52
                diameter = 0.43 * size + 0.15
                alpha = size * 0.93
            case .meteor:
                diameter = 1.78 * (1-u)
                tint = i % 4 == 0 || u < 0.33 ? start : end
                offset = i % 4 == 0 ? sin(u*15) * 0.75 : 0
                alpha = 0.44 * size
            case .rainbow:
                diameter = 1.48 * size
                tint = spectrum[min(spectrum.count - 1, i * spectrum.count / count)]
                alpha = 0.55 * size
            }
            return TrailMark(shape: shape, color: tint, lag: u, diameter: diameter,
                             offset: offset, rotation: rotation, opacity: alpha)
        }
    }
}

extension CosmeticArt {
    private static var stamps: [TrailMark.Shape: UIImage] = [:]
    private static var textures: [TrailMark.Shape: SKTexture] = [:]

    static func texture(_ shape: TrailMark.Shape) -> SKTexture {
        if let existing = textures[shape] { return existing }
        let t = SKTexture(image: stamp(shape))
        textures[shape] = t
        return t
    }

    private static func stamp(_ shape: TrailMark.Shape) -> UIImage {
        if let existing = stamps[shape] { return existing }
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            let c = context.cgContext
            c.translateBy(x: 20, y: 20)
            c.setFillColor(UIColor.white.cgColor)
            c.setStrokeColor(UIColor.white.cgColor)
            func dot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) {
                c.fillEllipse(in: CGRect(x: x-radius, y: y-radius, width: 2*radius, height: 2*radius))
            }
            switch shape {
            case .dot: dot(0,0,19)
            case .square: c.fill(CGRect(x: -17, y: -17, width: 34, height: 34))
            case .star, .diamond:
                c.addPath(starPath(points: shape == .star ? 5 : 4, radius: 20, inset: shape == .star ? 0.53 : 0.67))
                c.fillPath()
            case .paw:
                dot(0,8,10)
                dot(-13,-4,5)
                dot(13,-4,5)
                dot(0,-12,6)
            case .flower:
                for i in 0..<5 {
                    let angle = 2 * CGFloat.pi * CGFloat(i) / 5
                    dot(10*cos(angle), 10*sin(angle), 8.5)
                }
                c.setBlendMode(.clear)
                dot(0,0,5)
            case .ring:
                c.setLineWidth(6)
                c.strokeEllipse(in: CGRect(x: -16, y: -16, width: 32, height: 32))
            case .chevron:
                c.setLineWidth(9)
                c.setLineCap(.round)
                c.setLineJoin(.round)
                c.addLines(between: [CGPoint(x: -7, y: -14), CGPoint(x: 8, y: 0), CGPoint(x: -7, y: 14)])
                c.strokePath()
            }
        }
        stamps[shape] = image
        return image
    }

    /// Draw the actual trail stamps along a sample swipe, from lower left to upper right.
    static func preview(ball: Cosmetic?, trail: Cosmetic) -> UIImage {
        cached("preview-\(ball?.id ?? "trail")-\(trail.id)") {
            let combined = ball != nil
            let size = combined ? CGSize(width: 300, height: 108) : CGSize(width: 116, height: 60)
            return UIGraphicsImageRenderer(size: size).image { output in
                let c = output.cgContext
                let r: CGFloat = combined ? 35 : 14
                let x: CGFloat = combined ? 218 : 105
                let y: CGFloat = combined ? 48 : 24
                let length: CGFloat = combined ? 180 : 100
                for mark in TrailMark.marks(trail).reversed() {
                    let t = mark.lag
                    let curve = sin(t * .pi * 1.4) * sin(t * .pi) * 0.67
                    let d = mark.diameter * r * (combined ? 0.69 : 0.86)
                    let pos = CGPoint(x: x - length * t, y: y + r * (curve + t * 0.48 - mark.offset * 0.7))
                    c.saveGState()
                    c.translateBy(x: pos.x, y: pos.y)
                    c.rotate(by: -mark.rotation - 0.14)
                    c.setAlpha(min(1, mark.opacity * 1.2))
                    c.clip(to: CGRect(x: -d/2, y: -d/2, width: d, height: d), mask: stamp(mark.shape).cgImage!)
                    c.setFillColor(mark.color.cgColor)
                    c.fill(CGRect(x: -d/2, y: -d/2, width: d, height: d))
                    c.restoreGState()
                }
                if let ball {
                    c.setShadow(offset: .zero, blur: 22, color: Palette.hex(ball.primary, 0.85).cgColor)
                    thumbnail(ball).draw(in: CGRect(x: x-r, y: y-r, width: 2*r, height: 2*r))
                }
            }
        }
    }
}
