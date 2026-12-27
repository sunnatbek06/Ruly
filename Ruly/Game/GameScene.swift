import SpriteKit
import UIKit

final class GameScene: SKScene {
    private enum Stage { case title, playing, paused, dying, results }
    private enum Layer {
        static let world: CGFloat = 10, trail: CGFloat = 20, ghost: CGFloat = 21, ball: CGFloat = 22
        static let blackout: CGFloat = 30, frost: CGFloat = 35, hud: CGFloat = 40, bursts: CGFloat = 45, screen: CGFloat = 60
    }

    weak var menus: MenuState?
    private var lastPoint = CGPoint.zero
    private var accumulator: CGFloat = 0
    private var stage = Stage.title
    private var game: Game?
    private let sound = Sound()
    func mute(_ muted: Bool) { sound.isMuted = muted }
    private var insets = UIEdgeInsets.zero
    private var lastTime: TimeInterval = 0
    private var stageTime: CGFloat = 0
    private var finger: UITouch?
    private var frames = 0
    var onFirstFrames: (() -> Void)?

    // Play field
    private var backdrop = SKNode()
    private let world = SKNode()
    private var obstacleNodes: [Int: SKSpriteNode] = [:]
    private var wasFrozen = false
    private let ball = SKNode(), ballBody = SKSpriteNode(texture: Art.ball)
    private let ballGlow = GameScene.glow(Palette.hex(0xFFB519), 0.75)
    private let ghost = SKNode()
    private let stillRing = SKShapeNode(circleOfRadius: 1)
    private var ballTrail: [SKSpriteNode] = [], ghostTrail: [SKSpriteNode] = []
    private var playerSkin = Cosmetic.originalBall
    private var playerTexture = Art.ball
    private var trailMarks: [TrailMark] = []
    private let blackout = SKSpriteNode(texture: Art.blackout)
    private let frost = SKSpriteNode(color: Palette.hex(0x8FA9C4), size: .zero)

    // Overlays
    private let hud = SKNode()
    private let sideZone = SKSpriteNode(color: Palette.cyan, size: .zero)
    private let sideFill = SKSpriteNode(color: Palette.cyan, size: .zero)
    private let objective = SKLabelNode()
    private let scoreLabel = SKLabelNode(), frozenLabel = SKLabelNode(), hint = SKNode()
    private let pauseButton = SKSpriteNode(texture: Art.pause)
    private var tokens: [(rule: Rule, node: SKSpriteNode)] = []
    private var banner: (node: SKNode, ring: SKShapeNode, count: SKLabelNode, x: CGFloat)?
    private var shownScore = -1
    private var screen = SKNode()
    private var logoBall: SKNode?
    private var logoShadowBounce = 0

    // MARK: Setup

    override init() {
        super.init(size: CGSize(width: 402, height: 874))
        scaleMode = .resizeFill
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        backgroundColor = Palette.navy
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    private static func glow(_ color: UIColor, _ alpha: CGFloat) -> SKSpriteNode {
        let n = SKSpriteNode(texture: Art.glow)
        n.color = color; n.colorBlendFactor = 1; n.alpha = alpha; n.blendMode = .add
        return n
    }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = true
        world.zPosition = Layer.world
        addChild(world)

        for _ in 0..<TrailMark.capacity {
            for phantom in [false, true] {
                let n = SKSpriteNode(texture: Art.dot)
                n.color = phantom ? Palette.purple : Palette.ball
                n.colorBlendFactor = 1
                n.zPosition = Layer.trail
                n.alpha = 0
                addChild(n)
                if phantom { ghostTrail.append(n) } else { ballTrail.append(n) }
            }
        }
        ballGlow.size = CGSize(width: Art.ballRadius * 7.3, height: Art.ballRadius * 7.3)
        ball.addChild(ballGlow)
        ballBody.zPosition = 1
        ball.addChild(ballBody)
        ball.zPosition = Layer.ball
        addChild(ball)

        let haze = Self.glow(Palette.hex(0x9943FF), 0.6)
        haze.size = CGSize(width: Art.ballRadius * 5.5, height: Art.ballRadius * 5.5)
        ghost.addChild(haze)
        let body = SKSpriteNode(texture: Art.ghost)
        body.zPosition = 1
        ghost.addChild(body)
        ghost.zPosition = Layer.ghost
        addChild(ghost)

        stillRing.strokeColor = Palette.red
        stillRing.fillColor = .clear
        stillRing.zPosition = Layer.ball
        addChild(stillRing)

        blackout.zPosition = Layer.blackout
        addChild(blackout)
        frost.zPosition = Layer.frost
        frost.alpha = 0
        addChild(frost)

        hud.zPosition = Layer.hud
        for l in [scoreLabel, frozenLabel] { l.verticalAlignmentMode = .center; hud.addChild(l) }
        objective.verticalAlignmentMode = .center
        hud.addChild(objective)
        pauseButton.isAccessibilityElement = false
        pauseButton.accessibilityTraits = .button
        pauseButton.accessibilityLabel = "Pause"
        pauseButton.accessibilityCustomActions = [UIAccessibilityCustomAction(name: "Pause") { [weak self] _ in
            self?.pauseGame()
            return true
        }]
        hud.addChild(hint)
        for zone in [sideZone, sideFill] {
            zone.isHidden = true
            zone.zPosition = -1
            hud.addChild(zone)
        }
        sideZone.alpha = 0.11
        sideFill.alpha = 0.36
        addChild(hud)
        fill(hint, [("Drag anywhere to move", 20, .bold, Palette.white, 14), ("Lift your finger to freeze time", 15, .semibold, Palette.moon, -14)])
        set(frozenLabel, "TIME FROZEN", 16, .black, Palette.cyan)

        layoutNodes()
        #if DEBUG
        let args = UserDefaults.standard
        if args.bool(forKey: "autoplay") {
            let course = Challenge.courses.flatMap(\.allStages).first { $0.id == args.string(forKey: "course") }
            startRun(course.map { RunPlan(course: $0) } ?? RunPlan())
            return
        }
        #endif
        showTitle()
    }

    func layout(size: CGSize, insets: UIEdgeInsets) {
        guard size != self.size || insets != self.insets || backdrop.parent == nil else { return }
        self.insets = insets
        self.size = size
        if view != nil {
            layoutNodes()
            game?.resize(size, playArea: playArea)
            switch stage {
            case .title: showTitle()
            case .results: break
            default: break
            }
        }
    }

    private var top: CGFloat { size.height / 2 - max(insets.top, 20) }
    private var bottom: CGFloat { -size.height / 2 + max(insets.bottom, 14) }
    private var playArea: CGRect {
        Playfield.area(size: size, top: top, bottom: bottom)
    }

    private func layoutNodes() {
        backdrop.removeFromParent()
        backdrop = SKNode()
        let sky = SKSpriteNode(texture: Art.background(size), size: size)
        backdrop.addChild(sky)
        for i in 0..<42 {
            let isStar = i % 7 == 0
            let n = SKSpriteNode(texture: isStar ? Art.spark : Art.dot)
            let s = isStar ? CGFloat.random(in: 4...9) : .random(in: 1...2.4)
            n.size = CGSize(width: s, height: s)
            n.color = Palette.hex(0xA9C7FF); n.colorBlendFactor = 1
            n.position = CGPoint(x: .random(in: -0.5...0.5) * size.width, y: .random(in: -0.5...0.5) * size.height)
            let a = CGFloat.random(in: 0.15...0.5)
            n.alpha = a
            n.zPosition = 1
            n.run(.repeatForever(.sequence([.fadeAlpha(to: a * 0.35, duration: .random(in: 1...2)), .fadeAlpha(to: a, duration: .random(in: 1...2))])))
            backdrop.addChild(n)
        }
        addChild(backdrop)

        world.childNode(withName: "grid")?.removeFromParent()
        let side = hypot(size.width, size.height) + 40
        let grid = SKSpriteNode(texture: Art.grid(side: side), size: CGSize(width: side, height: side))
        grid.name = "grid"
        grid.zPosition = -1
        world.addChild(grid)

        // The clear circle is about 173 points wide at its faintest edge, as in the video.
        let cover = 173 / Art.blackoutHole
        blackout.size = CGSize(width: cover, height: cover)
        frost.size = size
        scoreLabel.position = CGPoint(x: 0, y: top - 24)
        objective.position = CGPoint(x: 0, y: top - 98)
        frozenLabel.position = CGPoint(x: 0, y: top - 55)
        pauseButton.position = CGPoint(x: size.width / 2 - 38, y: top - 28)
        hint.position = CGPoint(x: 0, y: 40)
    }

    // MARK: Text helpers

    private func set(_ l: SKLabelNode, _ s: String, _ size: CGFloat, _ weight: UIFont.Weight, _ color: UIColor) {
        l.attributedText = NSAttributedString(string: s, attributes: [.font: Art.font(size, weight), .foregroundColor: color])
    }
    private func label(_ s: String, _ size: CGFloat, _ weight: UIFont.Weight, _ color: UIColor, y: CGFloat, maxWidth: CGFloat = .infinity) -> SKLabelNode {
        let l = SKLabelNode()
        l.verticalAlignmentMode = .center
        set(l, s, size, weight, color)
        l.setScale(min(1, maxWidth / max(1, l.frame.width)))
        l.position.y = y
        return l
    }
    private func fill(_ n: SKNode, _ rows: [(String, CGFloat, UIFont.Weight, UIColor, CGFloat)]) {
        for r in rows { n.addChild(label(r.0, r.1, r.2, r.3, y: r.4)) }
    }

    // MARK: Screens

    private func go(_ s: Stage) {
        stage = s
        stageTime = 0
        pauseButton.removeFromParent()
        if s == .playing { hud.addChild(pauseButton) }
        pauseButton.isAccessibilityElement = s == .playing
    }

    private func newScreen() {
        screen.removeFromParent()
        screen = SKNode()
        screen.zPosition = Layer.screen
        addChild(screen)
        logoBall = nil
    }

    func showTitle() {
        game = nil
        finger = nil
        removeBanner()
        go(.title)
        setPlayVisible(false)
        newScreen()
        sound.setLayers(2)
        let k = min(size.width / 1250, size.height / 2700)

        // Obstacles drifting behind the logo.
        for (i, s) in ([(84, 316, 130, 130, 0, 15), (990, 437, 173, 148, 1, -13), (18, 1050, 168, 76, 0, -18),
                        (1050, 1735, 105, 105, 0, 12), (179, 1829, 92, 82, 1, 17), (705, 73, 148, 56, 0, 14)] as [(CGFloat, CGFloat, CGFloat, CGFloat, Int, CGFloat)]).enumerated() {
            let kind: Obstacle.Kind = s.4 == 1 ? .triangle : .block
            let n = SKSpriteNode(texture: Art.obstacle(kind, CGSize(width: (s.2 * k).rounded(), height: (s.3 * k).rounded())))
            n.position = CGPoint(x: (s.0 / 1080 - 0.5) * size.width, y: (0.5 - s.1 / 1920) * size.height)
            n.zRotation = s.5 * .pi / 180
            if s.4 == 1 { n.yScale = -1 }
            n.alpha = 0.88
            let d = 1.3 + Double(i) * 0.12
            let up = SKAction.moveBy(x: 4, y: 7, duration: d), turn = SKAction.rotate(byAngle: 0.2, duration: d * 1.2)
            up.timingMode = .easeInEaseOut; turn.timingMode = .easeInEaseOut
            n.run(.repeatForever(.sequence([up, up.reversed()])))
            n.run(.repeatForever(.sequence([turn, turn.reversed()])))
            screen.addChild(n)
        }
        let logo = SKNode()
        logo.position.y = size.height * 0.105
        logo.zRotation = 5 * .pi / 180
        logo.zPosition = 2
        let bob = SKAction.moveBy(x: 0, y: 5, duration: 1.05)
        bob.timingMode = .easeInEaseOut
        logo.run(.repeatForever(.sequence([bob, bob.reversed()])))
        let mark = Art.wordmark(height: 264 * k)
        let type = SKSpriteNode(texture: mark.texture, size: mark.size)
        type.name = "wordmark"
        logo.addChild(type)

        let streak = SKSpriteNode(texture: Art.bolt)
        streak.setScale(3.25 * k)
        streak.position.y = -229 * k
        logo.addChild(streak)

        let b = SKNode()
        let halo = Self.glow(Palette.hex(0xFFB519), 0.68)
        halo.size = CGSize(width: 445 * k, height: 445 * k)
        b.addChild(halo)
        let mascot = SKSpriteNode(texture: Art.mascot)
        mascot.setScale(114 * k / 48)
        mascot.name = "mascot"
        mascot.zPosition = 1
        b.addChild(mascot)
        b.zPosition = 5
        logo.addChild(b)
        logoBall = b
        screen.addChild(logo)

        if UIAccessibility.isReduceMotionEnabled { screen.speed = 0 }
        moveLogoBall()
    }

    private func moveLogoBall() {
        guard let b = logoBall else { return }
        let k = min(size.width / 1250, size.height / 2700)
        let q = UIAccessibility.isReduceMotionEnabled ? 1.5 : stageTime * 1.8
        let hop = Int(q), p = q - CGFloat(hop)
        let xs: [CGFloat] = [-330, -104, 106, 322, 106, -104]
        let a = xs[hop % xs.count], c = xs[(hop + 1) % xs.count]
        b.position = CGPoint(x: (a + (c - a) * p) * k, y: (230 + 165 * 4 * p * (1 - p)) * k)
        b.zRotation = (c > a ? 1 : -1) * 0.22 * sin(.pi * p)
        b.childNode(withName: "mascot")?.xScale = (c > a ? 1 : -1) * 114 * k / 48
        let squash = 0.16 * max(0, 1 - min(p, 1 - p) / 0.09)
        b.xScale = 1 + squash; b.yScale = 1 - squash
        if hop != logoShadowBounce {
            logoShadowBounce = hop
            b.parent?.childNode(withName: "wordmark")?.run(.sequence([.scaleY(to: 0.95, duration: 0.05), .scaleY(to: 1, duration: 0.15)]))
        }
    }

    func startRun(_ plan: RunPlan) {
        menus?.page = .playing
        finger = nil
        accumulator = 0
        go(.playing)
        newScreen()
        for n in obstacleNodes.values { n.removeFromParent() }
        obstacleNodes = [:]
        for t in tokens { t.node.removeFromParent() }
        tokens = []
        removeBanner()
        wasFrozen = true // Force a complete palette refresh including retries after a frozen run.
        ball.alpha = 1
        dressPlayer()
        world.removeAllActions()
        world.position = .zero
        shownScore = -1
        blackout.alpha = 0
        frost.alpha = 0
        let g = Game(size: size, playArea: playArea, plan: plan)
        game = g
        #if DEBUG
        let list = (UserDefaults.standard.string(forKey: "rules") ?? "").split(separator: ",").compactMap { Rule(rawValue: Int($0) ?? -1) }
        list.forEach(g.start)
        #endif
        setPlayVisible(true)
        sound.play(.start)
        sound.setLayers(1 + g.rules.count)
        for rule in g.rules { addToken(rule) }
        g.events.removeAll()
        for node in hint.children { node.removeFromParent() }
        let first = plan.challenge?.goal.instruction ?? "Drag anywhere to move"
        let second: String
        if let c = plan.challenge {
            second = c.goal.tip ?? "Drag to begin  ·  Lift to freeze"
            hint.addChild(label("STAGE \(c.number) / 3", 14, .heavy, Palette.cyan, y: 49))
        } else {
            second = plan.mode == .zen ? "Lift to freeze  ·  Pause to finish" : "Lift to freeze  ·  Freezing costs points"
        }
        fill(hint, [(first, 20, .bold, Palette.white, 14), (second, 15, .semibold, Palette.moon, -14)])
        draw(g, 0)
    }

    private func dressPlayer() {
        playerSkin = menus?.records.equipped(.ball) ?? .originalBall
        playerTexture = playerSkin.source == nil ? Art.ball : SKTexture(image: CosmeticArt.thumbnail(playerSkin))
        let style = menus?.records.equipped(.trail) ?? .originalTrail
        trailMarks = TrailMark.marks(style)
        for (i, node) in ballTrail.enumerated() {
            node.alpha = 0
            guard i < trailMarks.count else { continue }
            node.texture = CosmeticArt.texture(trailMarks[i].shape)
            node.zPosition = Layer.trail - CGFloat(i) * 0.01
        }
    }

    private func setPlayVisible(_ on: Bool) {
        for n in [hud, ball, ghost, blackout, stillRing] as [SKNode] { n.isHidden = !on }
        for n in ballTrail + ghostTrail { n.alpha = 0 }
        for n in obstacleNodes.values { n.isHidden = !on }
        frost.alpha = 0
        world.zRotation = 0
    }

    func pauseGame() {
        guard stage == .playing, let g = game, !g.isOver else { return }
        go(.paused)
        finger = nil
        g.wait()
        newScreen()
        menus?.page = .paused
    }

    func resume() {
        guard stage == .paused else { return }
        go(.playing)
        menus?.page = .playing
    }

    func endRun() {
        guard stage == .paused, let g = game else { return }
        removeBanner()
        finish(g)
    }

    private func crash(_ g: Game) {
        go(.dying)
        finger = nil
        sound.cut()
        sound.play(.impact)
        sound.thud()
        removeBanner()
        let shake = SKAction.sequence((0..<8).map { i in
            let r = 7 * (1 - CGFloat(i) / 8)
            return .move(to: CGPoint(x: .random(in: -r...r), y: .random(in: -r...r)), duration: 0.03)
        } + [.move(to: .zero, duration: 0.03)])
        if !UIAccessibility.isReduceMotionEnabled { world.run(shake) }
        // A heartbeat of stillness so you can see what hit you, then the burst.
        run(.sequence([.wait(forDuration: 0.28), .run { [weak self] in self?.burst(at: g.ball) },
                       .wait(forDuration: 1.05), .run { [weak self] in self?.finish(g) }]))
    }

    private func burst(at p: CGPoint) {
        setPlayVisible(false)
        let primary = Palette.hex(playerSkin.primary)
        let flash = Self.glow(primary, 0.9)
        flash.size = CGSize(width: 520, height: 520)
        flash.position = p; flash.zPosition = Layer.bursts
        addChild(flash)
        flash.run(.sequence([.fadeOut(withDuration: 0.25), .removeFromParent()]))
        for i in 0..<2 { ring(at: p, color: i == 0 ? Palette.white : primary, from: 20, to: 170 + 55 * CGFloat(i), time: 0.55 + 0.3 * Double(i)) }
        let colors = [primary, primary, Palette.hex(playerSkin.secondary), Palette.white, Palette.cyan]
        for i in 0..<(UIAccessibility.isReduceMotionEnabled ? 12 : 90) {
            let n = SKSpriteNode(texture: i % 6 == 0 ? Art.spark : Art.dot)
            n.color = colors[i % colors.count]; n.colorBlendFactor = 1
            let s = CGFloat.random(in: 3...11)
            n.size = CGSize(width: i % 4 == 0 ? s * 1.8 : s, height: i % 4 == 0 ? s * 0.7 : s)
            n.position = p; n.zPosition = Layer.bursts
            let a = CGFloat.random(in: 0...(2 * .pi)), d = CGFloat.random(in: 60...330), t = Double.random(in: 0.5...1.4)
            n.zRotation = a
            let fly = SKAction.move(by: CGVector(dx: cos(a) * d, dy: sin(a) * d - 40), duration: t)
            fly.timingMode = .easeOut
            n.run(.sequence([.group([fly, .scale(to: 0, duration: t), .rotate(byAngle: 4, duration: t)]), .removeFromParent()]))
            addChild(n)
        }
    }

    private func ring(at p: CGPoint, color: UIColor, from: CGFloat, to: CGFloat, time: Double) {
        let n = SKShapeNode(circleOfRadius: 100)
        n.strokeColor = color; n.fillColor = .clear; n.lineWidth = 2.5
        n.position = p; n.zPosition = Layer.bursts
        n.setScale(from / 100)
        let grow = SKAction.scale(to: to / 100, duration: time)
        grow.timingMode = .easeOut
        n.run(.sequence([.group([grow, .fadeOut(withDuration: time)]), .removeFromParent()]))
        addChild(n)
    }

    private func finish(_ g: Game) {
        guard stage != .results else { return }
        go(.results)
        setPlayVisible(false)
        newScreen()
        sound.setLayers(1)
        menus?.finished(g.summary)
    }

    // MARK: Touch

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard stage == .playing, let t = touches.first else { return }
        let p = t.location(in: self)
        if hypot(p.x - pauseButton.position.x, p.y - pauseButton.position.y) < 30 {
            pauseGame()
        } else if finger == nil {
            finger = t
            lastPoint = p
            game?.touching = true
        }
    }

    private func track(_ touch: UITouch) {
        let p = touch.location(in: self)
        if p != lastPoint { game?.drag(p.x - lastPoint.x, p.y - lastPoint.y) }
        lastPoint = p
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard stage == .playing, let f = finger, touches.contains(f) else { return }
        track(f)
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let f = finger, touches.contains(f) else { return }
        track(f)
        finger = nil
        game?.lift()
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let f = finger, touches.contains(f) else { return }
        finger = nil
        game?.lift(cancelled: true)
    }

    // MARK: Every frame

    override func update(_ now: TimeInterval) {
        let dt = CGFloat(min(1 / 30, max(0, now - lastTime)))
        lastTime = now
        frames += 1
        if frames == 4 { onFirstFrames?(); onFirstFrames = nil }
        stageTime += dt
        sound.update(Float(dt), muffled: stage == .paused || (stage == .playing && game?.isFrozen == true))
        if stage == .title { moveLogoBall() }
        guard stage == .playing, let g = game else { return }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "autoplay") {
            let freeze = CGFloat(UserDefaults.standard.double(forKey: "freezeAt"))
            let idle = CGFloat(UserDefaults.standard.double(forKey: "idleAt"))
            if freeze > 0, stageTime > freeze { g.touching = false } else if idle > 0, stageTime > idle { g.touching = true } else { AutoPilot().drive(g, dt) }
        }
        #endif
        // Fixed steps keep seeded courses consistent on 60 and 120 Hz displays.
        accumulator += dt
        let tick: CGFloat = 1 / 120
        while accumulator >= tick {
            g.update(tick)
            accumulator -= tick
        }
        for e in g.events { react(to: e, g) }
        g.events = []
        draw(g, dt)
    }

    private func react(to e: Game.Event, _ g: Game) {
        switch e {
        case .warned(let r):
            showBanner(r, phase: g.upcomingPhase)
            sound.play(.warning, volume: 0.7)
        case .started(let r):
            removeBanner()
            addToken(r)
            ring(at: g.ball, color: r.color, from: 15, to: 60, time: 0.45)
            sound.play(.rule)
            sound.tap()
            sound.setLayers(1 + g.rules.count)
        case .ended(let r):
            if let i = tokens.firstIndex(where: { $0.rule == r }) {
                let n = tokens.remove(at: i).node
                n.removeFromParent()
            }
        case .sideReached:
            ring(at: g.ball, color: Palette.cyan, from: 13, to: 45, time: 0.32)
            sound.play(.whoosh, volume: 0.7)
            sound.tap()
        case .nearMiss:
            sound.play(.whoosh, volume: 0.8)
        case .bumped:
            ring(at: g.ball, color: Palette.red, from: 20, to: 62, time: 0.45)
            sound.play(.impact, volume: 0.35)
            sound.tap()
        case .cleared:
            removeBanner()
            go(.dying)
            finger = nil
            sound.play(.rule)
            sound.tap()
            run(.sequence([.wait(forDuration: 0.2), .run { [weak self] in self?.burst(at: g.ball) },
                           .wait(forDuration: 0.62), .run { [weak self] in self?.finish(g) }]))
        case .died:
            draw(g, 0)
            crash(g)
        }
    }

    private func draw(_ g: Game, _ dt: CGFloat) {
        let frozen = g.isFrozen
        world.zRotation = g.angle

        // Pulse the colour instead of moving a sprite away from its collider.
        var shake: CGFloat = 0
        if let w = g.warning, w.left < 0.6, w.rule == .gravity { shake = 0.35 * (1 - w.left / 0.6) }
        var seen = Set<Int>()
        for o in g.obstacles {
            seen.insert(o.id)
            let n: SKSpriteNode
            if let old = obstacleNodes[o.id] {
                n = old
                if frozen != wasFrozen { n.texture = Art.obstacle(o.kind, o.size, frozen: frozen) }
            } else {
                n = SKSpriteNode(texture: Art.obstacle(o.kind, o.size, frozen: frozen))
                obstacleNodes[o.id] = n
                world.addChild(n)
            }
            let t = g.clock * 80 + CGFloat(o.id) * 7.7
            n.position = o.position
            n.color = .white
            n.colorBlendFactor = shake * (1 + sin(t)) / 2
            let y = g.onScreen(o.position).y
            let clearance = min(top - y, y - bottom)
            let fade = o.kind == .gate && g.isTurned ? 1 : max(0.18, min(1, (clearance - 20) / 82))
            n.alpha = g.opacity(of: o) * fade
            if o.kind == .triangle { n.yScale = g.pointingDown ? 1 : -1 }
        }
        for (id, n) in obstacleNodes where !seen.contains(id) {
            n.removeFromParent()
            obstacleNodes[id] = nil
        }

        // Ball, ghost and their tails.
        ball.position = g.ball
        ball.alpha = g.protection > 0 ? 0.65 + 0.24 * cos(g.clock * 14) : 1
        ball.setScale(g.ballRadius / Art.ballRadius)
        if frozen != wasFrozen {
            ballBody.texture = frozen && playerSkin.source == nil ? Art.frozenBall : playerTexture
            ballBody.color = Palette.frost
            ballBody.colorBlendFactor = frozen && playerSkin.source != nil ? 0.65 : 0
            ballGlow.color = frozen ? Palette.frost : Palette.hex(playerSkin.primary)
            for (node, mark) in zip(ballTrail, trailMarks) { node.color = frozen ? Palette.frost : mark.color }
        }
        drawPlayerTrail(g)
        let presence = g.ghostPresence
        ghost.alpha = presence == 1 ? 1 : presence * 0.6
        ghost.position = g.ghost
        ghost.setScale(g.ballRadius / Art.ballRadius)
        tail(ghostTrail, g, offset: Game.Tuning.ghostDelay, alpha: 0.11 * presence)

        // The ring that closes if you stand still.
        stillRing.isHidden = g.stillness < 0.15
        if !stillRing.isHidden {
            let r = g.ballRadius + 40 * (1 - g.stillness)
            stillRing.position = g.ball
            stillRing.setScale(r)
            stillRing.lineWidth = 3 / r
            stillRing.alpha = 0.35 + 0.65 * g.stillness
        }

        blackout.position = g.ball
        blackout.alpha = g.has(.blackout) ? ease(blackout.alpha, 1, dt * 3) : 0
        frost.alpha = ease(frost.alpha, frozen ? 0.2 : 0, dt * 2)
        wasFrozen = frozen

        let zone = g.targetSide
        sideFill.isHidden = zone == nil
        sideZone.isHidden = zone == nil
        if let zone {
            sideZone.size = zone.size
            sideZone.position = CGPoint(x: zone.midX, y: zone.midY)
            sideFill.size = CGSize(width: zone.width, height: zone.height * g.sideTime)
            sideFill.position = CGPoint(x: zone.midX, y: zone.minY + sideFill.size.height / 2)
        }

        // Score and messages.
        let s = frozen ? -Int(g.score) - 2 : Int(g.score)
        if s != shownScore {
            shownScore = s
            set(scoreLabel, Int(g.score).formatted(), 43, .black, frozen ? Palette.hex(0xFF869D) : Palette.white)
        }
        frozenLabel.isHidden = !frozen
        let target = g.plan.challenge?.goal.label(g) ?? (g.protection > 0 ? "−120   ·   SHIELDED" : "")
        if objective.attributedText?.string != target {
            set(objective, target, 15, .heavy, g.protection > 0 ? Palette.ball : Palette.cyan)
        }
        objective.isHidden = target.isEmpty || g.warning != nil || g.isWaiting
        hint.alpha = ease(hint.alpha, g.isWaiting ? 1 : 0, dt * 4)
        if g.isWaiting && dt == 0 { hint.alpha = 1 }
        for (i, t) in tokens.enumerated() {
            let x = 46 * (CGFloat(i) - CGFloat(tokens.count - 1) / 2)
            t.node.position.x += (x - t.node.position.x) * min(1, dt * 14)
        }
        if let b = banner, let w = g.warning {
            b.node.childNode(withName: "phase")?.isHidden = frozen
            let p = CGMutablePath()
            p.addArc(center: .zero, radius: 14.5, startAngle: .pi / 2, endAngle: .pi / 2 + 2 * .pi * max(0.001, w.left / Game.Tuning.warning), clockwise: false)
            b.ring.path = p
            let n = String(max(1, Int(w.left.rounded(.up))))
            if b.count.attributedText?.string != n { set(b.count, n, 16, .black, Palette.ink) }
        }
    }

    private func ease(_ v: CGFloat, _ goal: CGFloat, _ step: CGFloat) -> CGFloat {
        v < goal ? min(goal, v + step) : max(goal, v - step)
    }

    private func drawPlayerTrail(_ g: Game) {
        var previous = g.ball
        for (node, mark) in zip(ballTrail, trailMarks) {
            let p = g.ballPosition(secondsAgo: 0.24 * mark.lag)
            let dx = previous.x - p.x, dy = previous.y - p.y
            let length = hypot(dx, dy)
            let shift = mark.offset * g.ballRadius / max(length, 0.45)
            node.position = CGPoint(x: p.x - dy * shift, y: p.y + dx * shift)
            node.zRotation = mark.rotation + (length > 0.01 ? atan2(dy, dx) : 0)
            let d = g.ballRadius * mark.diameter
            node.size = CGSize(width: d, height: d)
            node.alpha = mark.opacity
            previous = p
        }
    }

    private func tail(_ nodes: [SKSpriteNode], _ g: Game, offset: CGFloat, alpha: CGFloat) {
        for (i, n) in nodes.enumerated() {
            let f = 1 - CGFloat(i + 1) / CGFloat(nodes.count + 1)
            n.position = g.ballPosition(secondsAgo: offset + 0.24 * (1 - f))
            let d = 1.75 * g.ballRadius * f
            n.size = CGSize(width: d, height: d)
            n.alpha = alpha * f
        }
    }

    // MARK: Banner and icons

    private func showBanner(_ r: Rule, phase: String) {
        removeBanner()
        let (texture, width) = Art.banner(r, maxWidth: size.width - 32)
        let n = SKNode()
        n.position = CGPoint(x: 0, y: top - Playfield.warningCenter)
        n.zPosition = 5
        n.addChild(SKSpriteNode(texture: texture))
        let caption = label(phase, 13, .heavy, Palette.cyan, y: 41)
        caption.name = "phase"
        n.addChild(caption)
        let ring = SKShapeNode()
        ring.strokeColor = Palette.ink; ring.lineWidth = 2.6; ring.lineCap = .round
        let count = label("2", 16, .black, Palette.ink, y: 0)
        let x = width / 2 - 26
        ring.position.x = x; count.position.x = x
        ring.zPosition = 1; count.zPosition = 1
        n.addChild(ring); n.addChild(count)
        n.setScale(0.7); n.alpha = 0
        n.run(.group([.scale(to: 1, duration: 0.13), .fadeIn(withDuration: 0.1)]))
        hud.addChild(n)
        banner = (n, ring, count, x)
    }
    private func removeBanner() {
        banner?.node.removeFromParent()
        banner = nil
    }
    private func addToken(_ r: Rule) {
        let n = SKSpriteNode(texture: Art.token(r))
        n.position = CGPoint(x: 46 * CGFloat(tokens.count) / 2, y: bottom + 24)
        n.setScale(0.01)
        n.run(.sequence([.scale(to: 1.2, duration: 0.16), .scale(to: 1, duration: 0.1)]))
        hud.addChild(n)
        tokens.append((r, n))
    }
}
