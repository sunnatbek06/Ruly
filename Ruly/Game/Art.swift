import CoreText
import SpriteKit
import UIKit

enum Palette {
    static let ball = hex(0xFFD23F), red = hex(0xFF4D6D), cyan = hex(0x3DF5FF), navy = hex(0x0B1026)
    static let white = hex(0xF7FBFF), purple = hex(0xBA85FF), ink = hex(0x07182F), moon = hex(0xB2CAFF)
    static let green = hex(0x7DFFB2), orange = hex(0xFFA45C), pink = hex(0xFF9ED8), dark = hex(0x010312)
    static let frost = hex(0xBFD6F2)

    static func hex(_ v: UInt32, _ a: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: a)
    }
}

extension Rule {
    var color: UIColor {
        switch self {
        case .gravity: return Palette.cyan
        case .double: return Palette.ball
        case .move: return Palette.orange
        case .rotate: return Palette.green
        case .ghost: return Palette.purple
        case .mirror: return Palette.pink
        case .blackout: return Palette.moon
        case .bounce: return Palette.red
        }
    }
}

/// Every picture in the game is drawn here in code, using the shapes from the demo video.
enum Art {
    static func font(_ size: CGFloat, _ weight: UIFont.Weight = .black) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight).fontDescriptor
        let fixedDigits = [[UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
                            UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector]]
        let round = (base.withDesign(.rounded) ?? base).addingAttributes([.featureSettings: fixedDigits])
        return UIFont(descriptor: round, size: size)
    }

    private static func image(_ size: CGSize, _ draw: (CGContext) -> Void) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { draw($0.cgContext) }
    }
    /// Draws with the origin in the middle.
    private static func centred(_ size: CGSize, _ draw: (CGContext) -> Void) -> SKTexture {
        SKTexture(image: image(size) { c in
            c.translateBy(x: size.width / 2, y: size.height / 2)
            draw(c)
        })
    }
    private static func gradient(_ stops: [(CGFloat, UIColor)]) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map(\.1.cgColor) as CFArray, locations: stops.map(\.0))!
    }
    private static func radial(_ c: CGContext, _ p: CGPoint, _ r: CGFloat, _ stops: [(CGFloat, UIColor)], fill: Bool = false) {
        c.drawRadialGradient(gradient(stops), startCenter: p, startRadius: 0, endCenter: p, endRadius: r,
                             options: fill ? .drawsAfterEndLocation : [])
    }

    // MARK: Scenery

    static func background(_ size: CGSize) -> SKTexture {
        SKTexture(image: image(size) { c in
            let p = CGPoint(x: size.width / 2, y: size.height * 0.475)
            radial(c, p, size.height * 0.66, [(0, Palette.hex(0x141F43)), (0.63, Palette.navy), (1, Palette.hex(0x060A1D))], fill: true)
            for (x, y, color) in [(0.81, 0.39, Palette.hex(0x442E98, 0.16)), (0, 0.7, Palette.hex(0x005889, 0.15))] {
                radial(c, CGPoint(x: size.width * x, y: size.height * y), size.width * 0.75, [(0, color), (1, color.withAlphaComponent(0))])
            }
        })
    }

    static func grid(side: CGFloat) -> SKTexture {
        SKTexture(image: image(CGSize(width: side, height: side)) { c in
            c.setStrokeColor(Palette.hex(0x7487DA, 0.11).cgColor)
            c.setLineWidth(0.7)
            for v in stride(from: side.truncatingRemainder(dividingBy: 66) / 2, to: side, by: 33) {
                c.strokeLineSegments(between: [CGPoint(x: v, y: 0), CGPoint(x: v, y: side), CGPoint(x: 0, y: v), CGPoint(x: side, y: v)])
            }
        })
    }

    static let glow = centred(CGSize(width: 128, height: 128)) { c in
        radial(c, .zero, 64, [(0, 1), (0.24, 0.72), (0.5, 0.28), (0.76, 0.06), (1, 0)].map { ($0.0, UIColor(white: 1, alpha: $0.1)) })
    }
    static let dot = centred(CGSize(width: 48, height: 48)) { c in
        c.setFillColor(UIColor.white.cgColor)
        c.fillEllipse(in: CGRect(x: -23, y: -23, width: 46, height: 46))
    }
    static let spark = centred(CGSize(width: 40, height: 40)) { c in
        c.scaleBy(x: 19, y: 19)
        c.move(to: CGPoint(x: 0, y: -1))
        for (x, y, cx, cy) in [(1, 0, 0.1, -0.1), (0, 1, 0.1, 0.1), (-1, 0, -0.1, 0.1), (0, -1, -0.1, -0.1)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            c.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: cx, y: cy))
        }
        c.setFillColor(UIColor.white.cgColor)
        c.fillPath()
    }
    /// Dark everywhere except a soft circle in the middle.
    static let blackout = centred(CGSize(width: 512, height: 512)) { c in
        radial(c, .zero, 48, [(0, 0), (0.48, 0), (0.64, 0.19), (0.78, 0.68), (0.94, 0.982), (1, 1)].map { ($0.0, Palette.dark.withAlphaComponent($0.1)) }, fill: true)
    }
    static let blackoutHole: CGFloat = 48 / 512

    // MARK: Ball

    /// Drawn at radius 30, scaled to fit.
    static let ballRadius: CGFloat = 30
    static let ball = marble([Palette.hex(0xFFE977), Palette.ball, Palette.hex(0xFFAC26)], rim: Palette.hex(0xFFF6C9))
    static let frozenBall = marble([Palette.hex(0xE6F2FF), Palette.hex(0xBCD6F3), Palette.hex(0x94B4DA)], rim: .white)
    private static func marble(_ k: [UIColor], rim: UIColor) -> SKTexture {
        centred(CGSize(width: 64, height: 64)) { c in
            let r = ballRadius
            c.saveGState()
            c.addEllipse(in: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r)); c.clip()
            radial(c, CGPoint(x: -r * 0.21, y: -r * 0.26), 1.44 * r, [(0, k[0]), (0.66, k[1]), (1, k[2])], fill: true)
            c.restoreGState()
            shine(c, r * 0.71, rim, 3.4)
        }
    }
    static let ghost = centred(CGSize(width: 64, height: 64)) { c in
        let r = ballRadius
        c.saveGState()
        c.addEllipse(in: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r)); c.clip()
        radial(c, .zero, r, [(0, Palette.hex(0x884AE0, 0.48)), (0.79, Palette.hex(0xAF66FF, 0.65)), (1, Palette.hex(0xDCADFF, 0.92))])
        c.restoreGState()
        c.setStrokeColor(Palette.hex(0xDEB8FF).cgColor); c.setLineWidth(2.4)
        c.strokeEllipse(in: CGRect(x: -r + 1, y: -r + 1, width: 2 * r - 2, height: 2 * r - 2))
        shine(c, r * 0.72, Palette.hex(0xE1C6FF, 0.6), 2.6)
    }
    private static func shine(_ c: CGContext, _ r: CGFloat, _ color: UIColor, _ width: CGFloat) {
        c.setStrokeColor(color.withAlphaComponent(0.8).cgColor); c.setLineWidth(width); c.setLineCap(.round)
        c.addArc(center: .zero, radius: r, startAngle: 212 * .pi / 180, endAngle: 256 * .pi / 180, clockwise: false)
        c.strokePath()
    }

    // MARK: Obstacles

    static let obstacleMargin: CGFloat = 24
    private static var obstacleCache: [String: SKTexture] = [:]
    static func obstacle(_ kind: Obstacle.Kind, _ size: CGSize, frozen: Bool = false) -> SKTexture {
        let key = "\(kind) \(size) \(frozen)"
        if let t = obstacleCache[key] { return t }
        let m = obstacleMargin
        let t = centred(CGSize(width: size.width + 2 * m, height: size.height + 2 * m)) { c in
            let box = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
            let path: CGPath
            if kind == .triangle {
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 0, y: box.maxY))
                for (a, b) in [(CGPoint(x: box.maxX, y: box.minY), CGPoint(x: box.minX, y: box.minY)),
                               (CGPoint(x: box.minX, y: box.minY), CGPoint(x: 0, y: box.maxY)),
                               (CGPoint(x: 0, y: box.maxY), CGPoint(x: box.maxX, y: box.minY))] {
                    if a.x == box.maxX { p.move(to: CGPoint(x: box.midX + box.width / 4, y: box.midY)) }
                    p.addArc(tangent1End: a, tangent2End: b, radius: 4)
                }
                p.closeSubpath()
                path = p
            } else {
                let r = min(size.width, size.height) * 0.228
                path = CGPath(roundedRect: box, cornerWidth: r, cornerHeight: r, transform: nil)
            }
            let k: [UIColor] = frozen
                ? [Palette.hex(0x9A93B8), Palette.hex(0x837C9F), Palette.hex(0x77708F)]
                : [Palette.hex(0xFF6A7E), Palette.red, Palette.hex(0xFF4166)]
            c.saveGState()
            c.setShadow(offset: .zero, blur: frozen ? 8 : 22, color: (frozen ? Palette.hex(0x8088AA, 0.3) : Palette.hex(0xFF224E, 0.6)).cgColor)
            c.addPath(path); c.setFillColor(k[1].cgColor); c.fillPath()
            c.restoreGState()
            c.saveGState()
            c.addPath(path); c.clip()
            c.drawLinearGradient(gradient([(0, k[0]), (0.36, k[1]), (1, k[2])]), start: CGPoint(x: 0, y: box.minY), end: CGPoint(x: 0, y: box.maxY), options: [])
            c.restoreGState()
            c.addPath(path); c.setStrokeColor(Palette.hex(0xFFFFFF, 0.28).cgColor); c.setLineWidth(0.9); c.strokePath()
        }
        obstacleCache[key] = t
        return t
    }

    // MARK: Rule icons, drawn in the video's 96-unit circle

    private static func icon(_ rule: Rule, _ color: UIColor, _ c: CGContext) {
        c.setStrokeColor(color.cgColor); c.setFillColor(color.cgColor)
        c.setLineWidth(7); c.setLineCap(.round); c.setLineJoin(.round)
        func line(_ p: [(CGFloat, CGFloat)]) {
            c.addLines(between: p.map { CGPoint(x: $0.0, y: $0.1) }); c.strokePath()
        }
        func arrow(_ x: CGFloat, _ y: CGFloat, _ dx: CGFloat, _ dy: CGFloat) {
            line([(x - 10 * dx - 9 * dy, y - 10 * dy - 9 * dx), (x, y), (x - 10 * dx + 9 * dy, y - 10 * dy + 9 * dx)])
        }
        switch rule {
        case .gravity:
            for y: CGFloat in [-13, 7] { line([(-22, y + 11), (0, y - 5), (22, y + 11)]) }
        case .double:
            c.fillEllipse(in: CGRect(x: -10, y: -10, width: 20, height: 20))
            for s: CGFloat in [-1, 1] {
                line([(4 * s, -22 * s), (22 * s, -22 * s), (22 * s, -4 * s)])
                line([(14 * s, -14 * s), (22 * s, -22 * s)])
            }
        case .move:
            c.fillEllipse(in: CGRect(x: 2, y: -11, width: 22, height: 22))
            line([(-24, 0), (-8, 0)]); line([(-16, -14), (-4, -14)]); line([(-16, 14), (-4, 14)])
        case .rotate:
            c.addArc(center: .zero, radius: 20, startAngle: -0.35 * .pi, endAngle: 1.25 * .pi, clockwise: false); c.strokePath()
            line([(-27, -15), (-14, -14), (-15, -1)])
        case .ghost:
            c.move(to: CGPoint(x: -22, y: 20)); c.addLine(to: CGPoint(x: -22, y: -4))
            c.addCurve(to: CGPoint(x: 22, y: -4), control1: CGPoint(x: -22, y: -33), control2: CGPoint(x: 22, y: -33))
            c.addLine(to: CGPoint(x: 22, y: 20))
            c.addQuadCurve(to: CGPoint(x: 17, y: 22), control: CGPoint(x: 22, y: 25))
            for p in [(11, 17), (3, 23)] as [(CGFloat, CGFloat)] { c.addLine(to: CGPoint(x: p.0, y: p.1)) }
            c.addQuadCurve(to: CGPoint(x: -3, y: 23), control: CGPoint(x: 0, y: 26))
            for p in [(-11, 17), (-17, 22)] as [(CGFloat, CGFloat)] { c.addLine(to: CGPoint(x: p.0, y: p.1)) }
            c.addQuadCurve(to: CGPoint(x: -22, y: 20), control: CGPoint(x: -22, y: 25))
            c.closePath()
            for x: CGFloat in [-8, 8] { c.addEllipse(in: CGRect(x: x - 3.75, y: -9.5, width: 7.5, height: 13)) }
            c.fillPath(using: .evenOdd)
        case .mirror:
            line([(0, -22), (0, -12)]); line([(0, -3), (0, 3)]); line([(0, 12), (0, 22)])
            arrow(-24, 0, -1, 0); arrow(24, 0, 1, 0)
        case .blackout:
            c.move(to: CGPoint(x: -3, y: -24))
            c.addCurve(to: CGPoint(x: 1, y: 24), control1: CGPoint(x: -34, y: -19), control2: CGPoint(x: -32, y: 24))
            c.addQuadCurve(to: CGPoint(x: 25, y: 6), control: CGPoint(x: 19, y: 24))
            c.addCurve(to: CGPoint(x: -3, y: -24), control1: CGPoint(x: 7, y: 14), control2: CGPoint(x: -12, y: -4))
            c.fillPath()
        case .bounce:
            line([(23, -24), (23, 24)])
            line([(-20, -22), (12, 0), (-8, 14)])
            c.fillEllipse(in: CGRect(x: -23, y: 9, width: 18, height: 18))
        }
    }

    private static var tokenCache: [Rule: SKTexture] = [:]
    /// Round icon, 35 points across, on a 52-point canvas for its glow.
    static func token(_ rule: Rule) -> SKTexture {
        if let t = tokenCache[rule] { return t }
        let t = centred(CGSize(width: 70, height: 70)) { c in
            c.scaleBy(x: 0.365, y: 0.365)
            let k = rule.color
            radial(c, .zero, 94, [(0, k.withAlphaComponent(0.2)), (1, k.withAlphaComponent(0))])
            let ring = CGRect(x: -46, y: -46, width: 92, height: 92)
            c.setFillColor(Palette.hex(0x0D1630).cgColor); c.fillEllipse(in: ring)
            c.setFillColor(k.withAlphaComponent(0.09).cgColor); c.fillEllipse(in: ring)
            c.setStrokeColor(k.withAlphaComponent(0.94).cgColor); c.setLineWidth(4); c.strokeEllipse(in: ring)
            icon(rule, k, c)
        }
        tokenCache[rule] = t
        return t
    }

    static let bannerHeight = Playfield.bannerHeight
    static func banner(_ rule: Rule, maxWidth: CGFloat) -> (texture: SKTexture, width: CGFloat) {
        var size: CGFloat = 20.5
        var text = NSAttributedString()
        repeat {
            text = NSAttributedString(string: rule.title, attributes: [.font: font(size), .foregroundColor: Palette.ink])
            size -= 0.5
        } while text.size().width > maxWidth - 100
        let w = text.size().width + 96, h = bannerHeight
        let texture = centred(CGSize(width: w + 40, height: h + 40)) { c in
            let box = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
            func shape(_ r: CGRect) { c.addPath(CGPath(roundedRect: r, cornerWidth: 12.5, cornerHeight: 12.5, transform: nil)) }
            c.saveGState()
            c.setShadow(offset: .zero, blur: 26, color: Palette.cyan.withAlphaComponent(0.6).cgColor)
            shape(box.offsetBy(dx: 0, dy: 2.2)); c.setFillColor(Palette.hex(0x0186AC).cgColor); c.fillPath()
            c.restoreGState()
            c.saveGState(); shape(box); c.clip()
            c.drawLinearGradient(gradient([(0, Palette.hex(0x75FBFF)), (1, Palette.cyan)]), start: CGPoint(x: 0, y: -h / 2), end: CGPoint(x: 0, y: h / 5), options: .drawsAfterEndLocation)
            c.restoreGState()
            c.saveGState(); c.translateBy(x: -w / 2 + 25, y: 0); c.scaleBy(x: 0.4, y: 0.4); icon(rule, Palette.ink, c); c.restoreGState()
            c.setStrokeColor(Palette.ink.withAlphaComponent(0.2).cgColor); c.setLineWidth(2.6)
            c.strokeEllipse(in: CGRect(x: w / 2 - 26 - 14.5, y: -14.5, width: 29, height: 29))
            text.draw(at: CGPoint(x: -w / 2 + 46, y: -text.size().height / 2))
        }
        return (texture, w)
    }

    // MARK: Buttons and logo

    static let pause = centred(CGSize(width: 44, height: 44)) { c in
        let r = CGRect(x: -18, y: -18, width: 36, height: 36)
        c.setFillColor(Palette.hex(0x151D39, 0.92).cgColor); c.fillEllipse(in: r)
        c.setStrokeColor(Palette.hex(0xA8B8E1, 0.5).cgColor); c.setLineWidth(1); c.strokeEllipse(in: r)
        for x: CGFloat in [-5.6, 1.6] {
            c.addPath(CGPath(roundedRect: CGRect(x: x, y: -7, width: 4, height: 14), cornerWidth: 2, cornerHeight: 2, transform: nil))
        }
        c.setFillColor(Palette.white.cgColor); c.fillPath()
    }

    static let crown = centred(CGSize(width: 64, height: 48)) { c in
        c.scaleBy(x: 0.38, y: 0.38); c.translateBy(x: 0, y: 58)
        c.setFillColor(Palette.ball.cgColor)
        c.addLines(between: [(-65, -92), (-27, -63), (0, -109), (27, -63), (65, -92), (49, -24), (-49, -24)].map { CGPoint(x: $0.0, y: $0.1) })
        c.closePath(); c.fillPath()
        for (x, y) in [(-65, -94), (0, -110), (65, -94)] as [(CGFloat, CGFloat)] { c.fillEllipse(in: CGRect(x: x - 9, y: y - 9, width: 18, height: 18)) }
        c.addPath(CGPath(roundedRect: CGRect(x: -49.5, y: -12, width: 99, height: 11), cornerWidth: 5, cornerHeight: 5, transform: nil)); c.fillPath()
    }

    // The title mascot follows the icon. Keep the in-game marble unobstructed.
    static let mascot = centred(CGSize(width: 100, height: 100)) { c in
        let navy = Palette.hex(0x070C28).cgColor
        c.saveGState()
        c.addEllipse(in: CGRect(x: -48, y: -48, width: 96, height: 96))
        c.clip()
        radial(c, CGPoint(x: -12, y: -25), 77, [
            (0, Palette.hex(0xFFF979)), (0.48, Palette.hex(0xFFE91B)), (1, Palette.hex(0xFFAC0B))
        ], fill: true)
        c.restoreGState()
        shine(c, 40, Palette.hex(0xFFFEEE), 6)
        for x: CGFloat in [-4, 23] {
            c.saveGState()
            c.translateBy(x: x, y: 2)
            c.setFillColor(UIColor.white.cgColor)
            c.fillEllipse(in: CGRect(x: -13, y: -20, width: 26, height: 40))
            c.setFillColor(navy)
            c.fillEllipse(in: CGRect(x: 1, y: -12, width: 9, height: 14))
            c.setStrokeColor(navy)
            c.setLineWidth(4)
            c.setLineCap(.round)
            c.strokeLineSegments(between: [CGPoint(x: -8, y: -24), CGPoint(x: 2, y: -29)])
            c.restoreGState()
        }
    }

    static let bolt = centred(CGSize(width: 200, height: 36)) { c in
        let points: [CGPoint] = [(-94, 4), (10, -13), (0, -1), (94, -4),
                                 (-15, 13), (-4, 1)].map { CGPoint(x: $0.0, y: $0.1) }
        c.setShadow(offset: .zero, blur: 6, color: Palette.cyan.withAlphaComponent(0.7).cgColor)
        c.addLines(between: points)
        c.closePath()
        c.setFillColor(Palette.cyan.cgColor)
        c.fillPath()
    }

    static func wordmark(height: CGFloat) -> (texture: SKTexture, size: CGSize) {
        let s = "RULY"
        let f = font(height / 0.705)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: f, .kern: -height * 0.03]))
        let path = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let n = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: n), spots = [CGPoint](repeating: .zero, count: n)
            CTRunGetGlyphs(run, CFRange(), &glyphs); CTRunGetPositions(run, CFRange(), &spots)
            for i in 0..<n {
                if let g = CTFontCreatePathForGlyph(f as CTFont, glyphs[i], nil) {
                    path.addPath(g, transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: spots[i].x, ty: 0))
                }
            }
        }
        let b = path.boundingBoxOfPath
        let k = height / 215
        let size = CGSize(width: b.width + 60 * k, height: b.height + 80 * k)
        let texture = centred(size) { c in
            c.translateBy(x: -b.midX, y: -b.midY)
            c.setLineJoin(.round)
            let edge = Palette.hex(0x829BDB)
            func draw(_ dy: CGFloat, fill: UIColor?, stroke: CGFloat = 0) {
                c.saveGState(); c.translateBy(x: 0, y: dy * k); c.addPath(path)
                if let fill { c.setFillColor(fill.cgColor); c.fillPath() } else {
                    c.setStrokeColor(Palette.hex(0x050919).cgColor); c.setLineWidth(stroke * k); c.strokePath()
                }
                c.restoreGState()
            }
            draw(15, fill: nil, stroke: 21); draw(0, fill: nil, stroke: 13)
            for dy in stride(from: 15 as CGFloat, to: 0, by: -1) { draw(dy, fill: edge) }
            c.addPath(path); c.clip()
            let stops: [(CGFloat, UIColor)] = [(0, .white), (1, Palette.hex(0xE1F2FF))]
            c.drawLinearGradient(gradient(stops), start: CGPoint(x: 0, y: b.minY), end: CGPoint(x: 0, y: b.maxY), options: [])
        }
        return (texture, size)
    }
}
