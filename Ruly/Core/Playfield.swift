import Foundation

enum Playfield {
    static let warningCenter: CGFloat = 98
    static let bannerHeight: CGFloat = 47
    static func area(size: CGSize, top: CGFloat, bottom: CGFloat) -> CGRect {
        let upper = top - warningCenter - bannerHeight / 2 - 8 - Game.Tuning.ballRadius
        let lower = bottom + 52 + Game.Tuning.ballRadius
        return CGRect(x: -size.width / 2 + 14, y: lower, width: size.width - 28,
                      height: max(1, upper - lower))
    }
}
