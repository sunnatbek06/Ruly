import SpriteKit
import UIKit

/// The collection, stage cards and SpriteKit player share the same artwork.
enum CosmeticArt {
    private static let images: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 96
        return cache
    }()

    static func cached(_ key: String, draw: () -> UIImage) -> UIImage {
        if let image = images.object(forKey: key as NSString) { return image }
        let image = draw()
        images.setObject(image, forKey: key as NSString)
        return image
    }

    static func thumbnail(_ item: Cosmetic) -> UIImage {
        cached(item.id) {
            switch item.design {
            case .ball(.classic): return UIImage(cgImage: Art.ball.cgImage())
            case .ball(.ruly): return UIImage(cgImage: Art.mascot.cgImage())
            case .ball(let pattern): return ball(pattern, item)
            case .trail: return preview(ball: nil, trail: item)
            }
        }
    }

    static func starPath(points: Int, radius: CGFloat, inset: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for i in 0..<(2 * points) {
            let a = CGFloat(i) * .pi / CGFloat(points) - .pi / 2
            let r = i.isMultiple(of: 2) ? radius : radius * inset
            let p = CGPoint(x: cos(a) * r, y: sin(a) * r)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }

    private static func ball(_ pattern: Cosmetic.Ball, _ item: Cosmetic) -> UIImage {
        // The disc occupies 60/64 of the texture, exactly like Art.ball.
        UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96)).image { renderer in
            let c = renderer.cgContext
            let a = Palette.hex(item.primary), b = Palette.hex(item.secondary)
            let white = UIColor.white, navy = Palette.hex(0x0B1636), gold = Palette.ball
            c.translateBy(x: 48, y: 48)
            c.setLineCap(.round)
            c.setLineJoin(.round)
            func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: UIColor) {
                c.setFillColor(color.cgColor)
                c.fillEllipse(in: CGRect(x: x-r, y: y-r, width: 2*r, height: 2*r))
            }
            func poly(_ points: [(CGFloat, CGFloat)], _ color: UIColor, width: CGFloat = 0) {
                c.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
                if width > 0 {
                    c.setLineWidth(width)
                    c.setStrokeColor(color.cgColor)
                    c.strokePath()
                } else {
                    c.closePath()
                    c.setFillColor(color.cgColor)
                    c.fillPath()
                }
            }
            func star(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: UIColor, points: Int = 4) {
                c.saveGState()
                c.translateBy(x: x, y: y)
                c.addPath(starPath(points: points, radius: r, inset: points == 4 ? 0.36 : 0.49))
                c.setFillColor(color.cgColor)
                c.fillPath()
                c.restoreGState()
            }
            let edge = CGRect(x: -45, y: -45, width: 90, height: 90)
            c.addEllipse(in: edge)
            c.clip()
            let colors = [white.withAlphaComponent(0.95).cgColor, a.cgColor, b.cgColor] as CFArray
            let base = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors,
                                  locations: [0, 0.31, 1])!
            c.drawRadialGradient(base, startCenter: CGPoint(x: -19, y: -28), startRadius: 0,
                                 endCenter: .zero, endRadius: 46, options: .drawsAfterEndLocation)
            c.saveGState()
            switch pattern {
            case .clouds:
                disc(17, -18, 13, gold)
                disc(-32, 14, 18, white)
                disc(-11, 13, 24, white)
                disc(15, 19, 16, white)
                poly([(-50, 17), (50, 17), (50, 27), (-50, 27)], white)
                disc(40, 28, 16, white)
                disc(28, 49, 21, a)
                disc(-31, 51, 23, a)
            case .rocket:
                star(-24, -17, 7, white)
                star(26, 18, 6, gold)
                c.rotate(by: .pi / 5)
                poly([(-9,15), (0,38), (9,15)], gold)
                poly([(-12,-4), (-25,20), (0,13), (25,20), (12,-4)], Palette.red)
                let ship = UIBezierPath()
                ship.move(to: CGPoint(x: 0, y: -36))
                ship.addQuadCurve(to: CGPoint(x: 12, y: 16), controlPoint: CGPoint(x: 22, y: -17))
                ship.addLine(to: CGPoint(x: -12, y: 16))
                ship.addQuadCurve(to: CGPoint(x: 0, y: -36), controlPoint: CGPoint(x: -22, y: -17))
                white.setFill()
                ship.fill()
                disc(0, -8, 10, navy)
                disc(0, -8, 6, Palette.cyan)
            case .cat:
                for sign: CGFloat in [-1, 1] {
                    poly([(sign*11,-21),(sign*28,-37),(sign*36,-12)], Palette.hex(0xF58F94))
                    disc(sign*16, 0, 5, navy)
                    disc(sign*26, 12, 6, Palette.hex(0xFF9AA3))
                    poly([(0,11),(sign*6,16),(sign*11,12)], navy, width: 3.5)
                }
                poly([(-6,6), (6,6), (0,12)], navy)
            case .ghost:
                disc(0, -5, 25, white)
                poly([(-25,-4),(-25,26),(-13,17),(0,28),(13,17),(25,26),(25,-4)], white)
                disc(-10, -5, 5, navy)
                disc(10, -5, 5, navy)
                disc(0, 7, 4, navy)
            case .eclipse:
                disc(0, 0, 37, navy)
                disc(5, -5, 30, white)
                disc(12, -12, 29, navy)
                star(7, -7, 14, gold)
                star(22, 4, 5, white)
            case .eight:
                disc(0, 0, 42, navy)
                disc(0, 0, 27, white)
                c.rotate(by: -0.24)
                for y: CGFloat in [-9, 9] {
                    disc(0, y, 11, navy)
                    disc(0, y, 4, white)
                }
            case .moon:
                for (x,y,r) in [(-20,-13,12),(14,-21,6),(13,12,16),(-17,23,5)] as [(CGFloat,CGFloat,CGFloat)] {
                    disc(x, y+2, r, white.withAlphaComponent(0.7))
                    disc(x, y, r, b)
                    disc(x, y+2, r-2, navy.withAlphaComponent(0.16))
                }
            case .planet:
                c.rotate(by: -0.38)
                for y: CGFloat in [-24, -10, 16, 29] {
                    poly([(-49,y), (49,y)], y > 10 ? b : white.withAlphaComponent(0.55), width: 6)
                }
                c.setLineWidth(8)
                c.setStrokeColor(navy.withAlphaComponent(0.4).cgColor)
                c.strokeEllipse(in: CGRect(x: -50,y: -10,width: 100,height: 25))
                c.setStrokeColor(white.cgColor)
                c.strokeEllipse(in: CGRect(x: -50,y: -13,width: 100,height: 25))
                disc(0,-7,13,a)
                poly([(-25,0), (25,0)], a, width: 12)
            case .basketball:
                c.rotate(by: 0.35)
                poly([(-45,0),(45,0)], navy, width: 4)
                poly([(0,-45),(0,45)], navy, width: 4)
                c.setLineWidth(4)
                c.setStrokeColor(navy.cgColor)
                for x: CGFloat in [-55,55] {
                    c.strokeEllipse(in: CGRect(x: x-36, y: -49, width: 72, height: 98))
                }
            case .split:
                c.rotate(by: 0.5)
                disc(0,0,45,navy)
                c.setFillColor(a.cgColor)
                c.fill(CGRect(x: -45,y: -45,width: 45,height: 90))
                disc(0,-22,22.5,a)
                disc(0,22,22.5,navy)
                disc(0,-22,8,navy)
                disc(0,22,8,a)
            case .robot:
                c.addPath(CGPath(roundedRect: CGRect(x:-35,y:-20,width:70,height:40), cornerWidth:15, cornerHeight:15, transform:nil))
                c.setFillColor(navy.cgColor)
                c.fillPath()
                for x: CGFloat in [-15,15] { poly([(x,-5),(x,5)], a, width: 8) }
                poly([(-8,27),(8,27)], white, width: 4)
            case .leaf:
                let leaf = UIBezierPath()
                leaf.move(to: CGPoint(x: -22, y: 19))
                leaf.addQuadCurve(to: CGPoint(x: 25, y: -25), controlPoint: CGPoint(x: -36, y: -29))
                leaf.addQuadCurve(to: CGPoint(x: -22, y: 19), controlPoint: CGPoint(x: 25, y: 36))
                Palette.hex(0x086747).setFill()
                leaf.fill()
                poly([(-26,25),(11,-11)], white, width: 4)
                poly([(-9,-5),(-9,8),(5,8)], white, width: 3)
            case .mint, .vortex:
                let count = pattern == .mint ? 6 : 3
                for _ in 0..<count {
                    let stripe = UIBezierPath()
                    stripe.move(to: .zero)
                    stripe.addQuadCurve(to: CGPoint(x: 50,y: 0), controlPoint: CGPoint(x: 14,y: -24))
                    stripe.addLine(to: CGPoint(x: 45,y: 26))
                    stripe.addQuadCurve(to: .zero, controlPoint: CGPoint(x: 32,y: -6))
                    white.setFill()
                    stripe.fill()
                    c.rotate(by: 2 * .pi / CGFloat(count))
                }
                if pattern == .vortex {
                    disc(0,0,18,navy)
                    star(0,0,13,a)
                }
            case .egg:
                for (x,y,r) in [(-12,-11,22),(10,-11,22),(15,8,22),(-5,14,23),(-20,5,17)] as [(CGFloat,CGFloat,CGFloat)] {
                    disc(x,y,r,white)
                }
                disc(0,0,19,Palette.hex(0xFFAC10))
                disc(-4,-6,6,a)
            case .bolt:
                poly([(7,-33),(-25,5),(-5,5),(-10,34),(25,-9),(5,-9)], gold)
            case .star:
                disc(0,0,37,navy)
                c.rotate(by: CGFloat((item.source?.seed ?? 0) % 43) / 80 - 0.26)
                star(0,0,32,a,points: 5)
                star(0,0,17,b,points: 5)
                star(0,0,9,white)
            case .classic, .ruly: break
            }
            c.restoreGState()
            c.setLineWidth(3)
            c.setStrokeColor(white.withAlphaComponent(0.78).cgColor)
            c.strokeEllipse(in: edge.insetBy(dx: 1.5, dy: 1.5))
        }
    }
}
