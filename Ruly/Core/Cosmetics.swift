import Foundation

/// Each item is identified by the winning stage, including the date of a daily run.
/// The existing clear history doubles as the player's inventory.
struct Cosmetic: Identifiable, Equatable {
    enum Kind: String, CaseIterable {
        case ball = "Balls", trail = "Trails"
        var singular: String { self == .ball ? "Ball" : "Trail" }
    }
    enum Ball: CaseIterable {
        case classic, clouds, rocket, cat, ghost, eclipse, eight, moon, planet, basketball
        case split, robot, leaf, mint, vortex, egg, bolt, ruly, star
    }
    enum Trail: CaseIterable {
        case classic, jets, paws, confetti, rings, stars, diamonds, aurora, pixels
        case lightning, twins, pulse, flowers, helix, embers, meteor, rainbow
    }
    enum Design: Equatable { case ball(Ball), trail(Trail) }

    let source: Challenge?
    let name: String
    let design: Design
    let primary: UInt32
    let secondary: UInt32

    var kind: Kind {
        if case .ball = design { return .ball }
        return .trail
    }
    var id: String { source?.id ?? "default-\(kind.rawValue)" }
    var isDaily: Bool { source?.isDaily == true }
    var dateLabel: String? {
        guard let source, source.isDaily else { return nil }
        let date = source.stage(1).seed
        return String(format: "%02d/%02d/%02d", Int(date / 100 % 100), Int(date % 100), Int(date / 10000 % 100))
    }

    private init(_ source: Challenge?, _ name: String, _ design: Design, _ primary: UInt32, _ secondary: UInt32) {
        self.source = source
        self.name = name
        self.design = design
        self.primary = primary
        self.secondary = secondary
    }

    static let originalBall = Cosmetic(nil, "Sunbeam", .ball(.classic), 0xFFD23F, 0xFFAC26)
    static let originalTrail = Cosmetic(nil, "Afterglow", .trail(.classic), 0xFFD23F, 0xFFD23F)

    static let permanent: [Cosmetic] = Challenge.courses.flatMap(\.allStages).compactMap { reward(for: $0) }

    static func reward(for c: Challenge) -> Cosmetic? {
        if c.isDaily { return daily(c) }
        switch c.id {
        case "up":          return Cosmetic(c, "Cloud nine", .ball(.clouds), 0x51EDFF, 0x2470EF)
        case "up-s2":       return Cosmetic(c, "Jetstream", .trail(.jets), 0xB3FFFF, 0x52A2FF)
        case "up-s3":       return Cosmetic(c, "Liftoff", .ball(.rocket), 0x567EFF, 0x193477)
        case "close":       return Cosmetic(c, "Paw prints", .trail(.paws), 0xFFF1D7, 0xFF95C3)
        case "close-s2":    return Cosmetic(c, "Mochi", .ball(.cat), 0xFFF1D2, 0xFFA675)
        case "close-s3":    return Cosmetic(c, "Confetti", .trail(.confetti), 0xFF8CD7, 0x68FFE1)
        case "loop":        return Cosmetic(c, "Boo", .ball(.ghost), 0x55F6D9, 0x116A9D)
        case "loop-s2":     return Cosmetic(c, "Echoes", .trail(.rings), 0x76FFE0, 0x4AC6FF)
        case "loop-s3":     return Cosmetic(c, "Eclipse", .ball(.eclipse), 0xFFBE54, 0xFF8426)
        case "rush":        return Cosmetic(c, "Lucky stars", .trail(.stars), 0xFFF175, 0xFFB74A)
        case "rush-s2":     return Cosmetic(c, "Eight ball", .ball(.eight), 0x83A8DE, 0x122045)
        case "rush-s3":     return Cosmetic(c, "Royal flush", .trail(.diamonds), 0xFFE87D, 0xFF84CC)
        case "night":       return Cosmetic(c, "Moonstone", .ball(.moon), 0xE5F7FF, 0x85A3DF)
        case "night-s2":    return Cosmetic(c, "Aurora", .trail(.aurora), 0x62FFC0, 0x6198FF)
        case "night-s3":    return Cosmetic(c, "Saturn", .ball(.planet), 0xFFDD90, 0xF37EA2)
        case "rebound":     return Cosmetic(c, "Pop rocks", .trail(.pixels), 0xCBFF46, 0x3AFFAF)
        case "rebound-s2":  return Cosmetic(c, "Hoops", .ball(.basketball), 0xFFBC44, 0xF3751E)
        case "rebound-s3":  return Cosmetic(c, "Voltage", .trail(.lightning), 0xF5FFFF, 0x13DFFF)
        case "switch":      return Cosmetic(c, "Flip side", .ball(.split), 0x73FFEA, 0x158FB3)
        case "switch-s2":   return Cosmetic(c, "Twin fins", .trail(.twins), 0x67FBFF, 0xFF8BDA)
        case "switch-s3":   return Cosmetic(c, "Bit bot", .ball(.robot), 0x91FAFF, 0x429CFF)
        case "steady":      return Cosmetic(c, "Heartbeat", .trail(.pulse), 0xFFADD7, 0xFF69C4)
        case "steady-s2":   return Cosmetic(c, "Matcha", .ball(.leaf), 0xBBFF58, 0x13AB81)
        case "steady-s3":   return Cosmetic(c, "Petals", .trail(.flowers), 0xFFE5F3, 0xFF77CA)
        case "spin":        return Cosmetic(c, "Peppermint", .ball(.mint), 0x85FFE6, 0x06BFA3)
        case "spin-s2":     return Cosmetic(c, "Helix", .trail(.helix), 0xA9F8FF, 0xB6FF6F)
        case "spin-s3":     return Cosmetic(c, "Vortex", .ball(.vortex), 0x77F2FF, 0x244CB7)
        case "chain":       return Cosmetic(c, "Embers", .trail(.embers), 0xFFEF83, 0xFF9126)
        case "chain-s2":    return Cosmetic(c, "Sunny side", .ball(.egg), 0xFFF2BB, 0xFFB945)
        case "chain-s3":    return Cosmetic(c, "Meteor", .trail(.meteor), 0xFFF695, 0xFF7293)
        case "alarm":       return Cosmetic(c, "Overdrive", .ball(.bolt), 0x74CBFF, 0x2755CB)
        case "alarm-s2":    return Cosmetic(c, "Prism", .trail(.rainbow), 0x85FCFF, 0xFF94CF)
        case "alarm-s3":    return Cosmetic(c, "Ruly", .ball(.ruly), 0xFFF435, 0xFFAC0B)
        default: return nil
        }
    }

    // A date owns its editions forever. These draws never consume the playfield's RNG.
    private static func daily(_ c: Challenge) -> Cosmetic {
        let key = c.stage(1).seed
        let palettes: [(String, UInt32, UInt32)] = [
            ("Glacier", 0xAEFFFF, 0x3993FF), ("Sorbet", 0xFFED88, 0xFF78BD),
            ("Kiwi", 0xD8FF6A, 0x33D59F), ("Candy", 0xFFB6EF, 0x7C86FF),
            ("Soda", 0x64FFF5, 0x0284B7), ("Honey", 0xFFF6B4, 0xFF9935),
            ("Dawn", 0xFFE6E3, 0xFF8B7A), ("Mint", 0xB6FFCC, 0x19ABCB),
            ("Berry", 0xFFA4F0, 0xCE50AF), ("Pearl", 0xF3FFFC, 0x7899D7),
            ("Lime", 0xF9FF79, 0x8DBB27), ("Neon", 0x68F3FF, 0xEC75E6)
        ]
        let (name, a, b) = palettes[Int((key + UInt64(c.number * 5)) % UInt64(palettes.count))]
        if c.number == 2 {
            let patterns: [Ball] = [.mint, .vortex, .split, .planet, .clouds, .robot, .moon]
            return Cosmetic(c, name + " orb", .ball(patterns[Int(key % 7)]), a, b)
        }
        if c.number == 3 { return Cosmetic(c, name + " nova", .ball(.star), a, b) }
        let trails: [Trail] = [.stars, .helix, .rings, .jets, .flowers, .aurora, .diamonds]
        return Cosmetic(c, name + " dust", .trail(trails[Int(key % 7)]), a, b)
    }

    /// Reconstruct earned dailies from their local calendar keys, independent of today's time zone.
    static func fromStageID(_ id: String) -> Cosmetic? {
        guard id.hasPrefix("day-") else { return permanent.first { $0.id == id } }
        let parts = id.split(separator: "-")
        guard parts.count >= 2, parts[1].count == 8, let date = Int(parts[1]) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let components = DateComponents(year: date / 10000, month: date / 100 % 100, day: date % 100)
        guard let day = calendar.date(from: components),
              let stage = Challenge.daily(day, zone: calendar.timeZone).allStages.first(where: { $0.id == id })
        else { return nil }
        return reward(for: stage)
    }
}

extension Records {
    func owns(_ item: Cosmetic) -> Bool {
        guard let source = item.source else { return true }
        return completed(source)
    }

    func inventory(on date: Date = Date()) -> [Cosmetic] {
        let today = Challenge.daily(date).allStages.compactMap(Cosmetic.reward)
        let older = dailyIDs.subtracting(today.map(\.id)).sorted(by: >).compactMap(Cosmetic.fromStageID)
        return [.originalBall, .originalTrail] + Cosmetic.permanent + today + older
    }
}
