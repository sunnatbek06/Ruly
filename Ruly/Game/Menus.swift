import SwiftUI
import SpriteKit

/// The scene owns simulation. Menus only update on a screen or preference change.
final class MenuState: ObservableObject {
    enum Page: Equatable { case home, modes, skins, challenges, stages(Challenge), stats, playing, paused, results }
    @Published var page = Page.home
    @Published var records = Records.load()
    @Published var muted = UserDefaults.standard.bool(forKey: "muted")
    @Published var result: RunResult?
    weak var scene: GameScene?
    var plan = RunPlan()
    var skinOrigin: Cosmetic?

    func equip(_ item: Cosmetic) {
        guard records.owns(item) else { return }
        records.equip(item)
        records.save()
    }

    func start(_ newPlan: RunPlan) {
        guard let scene else { return }
        if let c = newPlan.challenge, !records.unlocked(c) { return }
        skinOrigin = nil
        plan = newPlan
        scene.startRun(newPlan)
    }
    func choose(_ mode: Mode) {
        records.selected = mode
        records.save()
        home()
    }
    func home() {
        skinOrigin = nil
        scene?.showTitle()
        page = .home
    }
    func finished(_ summary: RunSummary) {
        result = records.record(summary)
        records.save()
        page = .results
    }
    func toggleSound() {
        muted.toggle()
        scene?.mute(muted)
    }
}

let gold = Color(uiColor: Palette.ball)
let ice = Color(uiColor: Palette.cyan)
let mist = Color(uiColor: Palette.moon)
let ink = Color(uiColor: Palette.navy)
let lilac = Color(uiColor: Palette.purple)
let coral = Color(uiColor: Palette.red)
let mint = Color(uiColor: Palette.green)

private extension Mode {
    var tint: Color {
        switch self {
        case .classic: return gold
        case .chaos: return lilac
        case .hardcore: return coral
        case .zen: return mint
        }
    }
}

private struct ArcadePress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) var reduced
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduced ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.76 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

extension View {
    func card(_ accent: Color = .white, active: Bool = false) -> some View {
        background(RoundedRectangle(cornerRadius: 21, style: .continuous)
            .fill(active ? accent.opacity(0.105) : Color(red: 0.09, green: 0.13, blue: 0.25).opacity(0.96)))
            .overlay(RoundedRectangle(cornerRadius: 21, style: .continuous)
                .strokeBorder(accent.opacity(active ? 0.68 : 0.14), lineWidth: active ? 1.7 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 21))
    }
    func kicker(_ color: Color = mist) -> some View {
        font(.system(size: 13, weight: .heavy, design: .rounded))
            .tracking(1.4).foregroundStyle(color).textCase(.uppercase)
    }
}

struct MenuOverlay: View {
    @ObservedObject var state: MenuState
    private var mode: Mode { state.records.selected }
    private var reminder: String {
        switch mode {
        case .classic: return "Solo rules every 15s, then combos"
        case .chaos: return "Solo rules every 8s, then combos"
        case .hardcore: return "Solo rules every 12s  ·  Faster blocks"
        case .zen: return "Five solo rules, then pairs  ·  No game over"
        }
    }

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let pad = min(34, geo.size.width * 0.066)
            ZStack {
                switch state.page {
                case .playing: EmptyView()
                case .home: home(h, pad)
                case .paused: pause(h, pad)
                case .results:
                    if let result = state.result { results(result, h, pad) }
                case .skins:
                    VStack(spacing: 16) {
                        panelHeader("Skins", back: nil).padding(.horizontal, pad)
                        Skins(state: state, height: h, pad: pad)
                    }
                    .padding(.top, h * 0.08)
                    .background(panelBackground)
                case .modes: panel("Modes", h, pad) { modes }
                case .challenges: panel("Challenges", h, pad) { challenges }
                case .stages(let c):
                    if c.isDaily {
                        TimelineView(.periodic(from: .now, by: 60)) { tick in
                            stagePanel(.daily(tick.date), h, pad)
                        }
                    } else {
                        stagePanel(c, h, pad)
                    }
                case .stats: panel("Stats", h, pad) { stats }
                }
            }
            .frame(width: geo.size.width, height: h)
            .fontDesign(.rounded)
            .foregroundStyle(.white)
            .buttonStyle(ArcadePress())
        }
        .allowsHitTesting(state.page != .playing)
    }

    private func circle(_ name: String, _ label: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Image(systemName: name).font(.system(size: 18, weight: .bold))
                .frame(width: 46, height: 46)
                .background(ink.opacity(0.82), in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.19)))
                .contentShape(Circle())
        }.accessibilityLabel(label)
    }
    private var sound: some View {
        circle(state.muted ? "speaker.slash.fill" : "speaker.wave.2.fill",
               state.muted ? "Turn sound on" : "Mute sound", perform: state.toggleSound)
    }
    private func action(_ label: String, _ glyph: String, _ color: Color = gold,
                        perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(spacing: 11) {
                Image(systemName: glyph).font(.system(size: 19, weight: .heavy))
                Text(label).font(.system(size: 24, weight: .black, design: .rounded))
                    .minimumScaleFactor(0.75).lineLimit(1)
            }
            .foregroundStyle(ink).padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: color.opacity(0.23), radius: 15, y: 6)
        }
        .accessibilityLabel(label)
    }

    private func shortcut(_ title: String, _ symbol: String, _ color: Color, _ page: MenuState.Page) -> some View {
        Button { state.page = page } label: {
            VStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 23, weight: .bold))
                    .foregroundStyle(color).frame(height: 26)
                Text(title).font(.system(size: 15, weight: .bold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.72)
            }
            .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 85).card()
        }.accessibilityLabel(title)
    }

    private func home(_ h: CGFloat, _ pad: CGFloat) -> some View {
        let best = state.records.stats(mode).best
        return VStack(spacing: 0) {
            HStack {
                if best > 0 {
                    Label("Best \(best.formatted())", systemImage: "trophy.fill")
                        .font(.system(size: 16, weight: .heavy, design: .rounded)).foregroundStyle(gold)
                }
                Spacer(minLength: 4)
                Button { state.page = .skins } label: {
                    HStack(spacing: 5) {
                        ItemIcon(item: state.records.equipped(.ball), size: 24)
                        Text("Skins").font(.subheadline.weight(.heavy))
                    }
                    .padding(.horizontal, 12).frame(height: 46)
                    .background(ink.opacity(0.82), in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.19)))
                }
                .accessibilityLabel("Skins")
                sound
            }
            .padding(.top, h * 0.078)
            Spacer()
            VStack(spacing: h < 730 ? 13 : 20) {
                Text(reminder).font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(mist).lineLimit(1).minimumScaleFactor(0.75)
                action("Play \(mode.title)", "play.fill", mode.tint) {
                    state.start(RunPlan(mode: mode))
                }
                HStack(spacing: 10) {
                    shortcut("Modes", "square.stack.3d.up.fill", lilac, .modes)
                    shortcut("Challenges", "flag.checkered", ice, .challenges)
                    shortcut("Stats", "chart.bar.fill", gold, .stats)
                }
            }
            .padding(.bottom, min(108, h * 0.12))
        }
        .padding(.horizontal, pad)
    }

    @State private var lastCourse: String?

    private func stagePanel(_ c: Challenge, _ h: CGFloat, _ pad: CGFloat) -> some View {
        panel(c.name, h, pad, back: {
            if state.skinOrigin != nil {
                state.page = .skins
            } else {
                lastCourse = c.isDaily ? nil : c.courseID
                state.page = .challenges
            }
        }) { stages(c) }
    }

    private var panelBackground: some View {
        LinearGradient(colors: [Color(red: 0.09, green: 0.14, blue: 0.29), ink, ink],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private func panelHeader(_ name: String, back: (() -> Void)?) -> some View {
        let destination = state.skinOrigin == nil ? "challenges" : "skins"
        return HStack {
            circle("chevron.left", back == nil ? "Back to home" : "Back to " + destination, perform: back ?? state.home)
            Spacer()
            Text(name).font(.system(size: 28, weight: .black, design: .rounded)).lineLimit(1).minimumScaleFactor(0.65)
            Spacer()
            sound
        }
    }

    private func panel<C: View>(_ name: String, _ h: CGFloat, _ pad: CGFloat,
                                back: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View {
        VStack(spacing: 18) {
            panelHeader(name, back: back).padding(.horizontal, pad)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) { content() }
                        .padding(.horizontal, pad).padding(.top, 5).padding(.bottom, 58)
                }
                .onAppear {
                    if state.page == .challenges, let id = lastCourse {
                        proxy.scrollTo(id, anchor: .center)
                        lastCourse = nil
                    }
                }
            }
        }
        .padding(.top, h * 0.08)
        .background(panelBackground)
    }

    private var modes: some View {
        Group {
            Text("One rule at a time").kicker(ice)
            Text("Play each rule solo before they combine. Survive four pairs to reach trios, then four trios to reach four rules. Zen stops at pairs.")
                .font(.subheadline.weight(.semibold)).foregroundStyle(mist)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Mode.allCases) { m in
                Button { state.choose(m) } label: {
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: m.symbol).font(.system(size: 22, weight: .heavy))
                            .frame(width: 45, height: 45).foregroundStyle(m.tint)
                            .background(m.tint.opacity(0.13), in: Circle())
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(m.title).font(.title2.weight(.black))
                                Spacer()
                                if m == mode { Image(systemName: "checkmark.circle.fill").foregroundStyle(m.tint) }
                            }
                            Text(m.description).foregroundStyle(mist).font(.subheadline.weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Every \(Int(m.interval))s   ·   Best \(state.records.stats(m).best.formatted())")
                                .font(.footnote.weight(.bold)).foregroundStyle(m.tint)
                        }
                    }
                    .multilineTextAlignment(.leading).padding(17).card(m.tint, active: m == mode)
                }.accessibilityLabel("\(m.title). \(m.description)").accessibilityAddTraits(m == mode ? .isSelected : [])
            }
        }
    }

    private func course(_ c: Challenge, _ index: Int) -> some View {
        let next = state.records.nextStage(for: c)
        let count = c.allStages.filter(state.records.completed).count
        let tint = count == 3 ? mint : (c.isDaily ? ice : next.mode.tint)
        return Button {
            state.page = .stages(c)
        } label: {
            HStack(spacing: 13) {
                ZStack {
                    Circle().fill(tint.opacity(0.12))
                    if count == 3 || c.isDaily {
                        Image(systemName: count == 3 ? "checkmark" : "sun.max.fill")
                    } else { Text(String(format: "%02d", index)) }
                }
                .font(.system(size: 18, weight: .black, design: .rounded)).foregroundStyle(tint)
                .frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 6) {
                    Text(c.name).font(.title3.weight(.black))
                    Text(count == 3 ? "All stages cleared" : next.goal.instruction)
                        .font(.subheadline.weight(.semibold)).foregroundStyle(count == 3 ? mint : mist)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 5) {
                        ForEach(1...3, id: \.self) { n in
                            Capsule().fill(n <= count ? mint : Color.white.opacity(0.18))
                                .frame(width: 20, height: 5)
                        }
                        Text("\(count)/3").font(.caption.bold()).foregroundStyle(mist).padding(.leading, 4)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.subheadline.bold()).foregroundStyle(tint)
            }
            .padding(15).multilineTextAlignment(.leading).card(tint, active: c.isDaily)
        }
        .accessibilityLabel("\(c.name), \(count) of 3 stages cleared")
        .accessibilityHint("Choose a stage")
    }

    private func stages(_ course: Challenge) -> some View {
        let current = state.records.nextStage(for: course)
        let count = course.allStages.filter(state.records.completed).count
        return Group {
            HStack {
                Text(course.isDaily ? "Today" : "Stages").kicker(ice)
                Spacer()
                Text("\(count) / 3 cleared").font(.subheadline.bold()).foregroundStyle(mist)
            }
            ForEach(course.allStages) { c in
                let done = state.records.completed(c)
                let locked = !state.records.unlocked(c)
                let color = done ? mint : (locked ? mist : c.mode.tint)
                let best = state.records.best(RunPlan(course: c))
                Button { state.start(RunPlan(course: c)) } label: {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 10) {
                            Text("Stage \(c.number)").font(.title3.weight(.black))
                            Text(c.mode.title).font(.caption.weight(.heavy))
                                .padding(.horizontal, 9).padding(.vertical, 5)
                                .background(color.opacity(0.12), in: Capsule())
                            Spacer()
                            Image(systemName: locked ? "lock.fill" : (done ? "checkmark.circle.fill" : "play.fill"))
                        }.foregroundStyle(color)
                        Text(c.goal.instruction).font(.headline.weight(.heavy))
                        if let tip = c.goal.tip {
                            Text(tip).font(.subheadline.weight(.semibold)).foregroundStyle(mist)
                        }
                        if !c.sequence.isEmpty {
                            Text(c.sequenceLabel)
                                .font(.footnote.weight(.bold)).foregroundStyle(mist)
                        }
                        if let reward = Cosmetic.reward(for: c) {
                            HStack(spacing: 7) {
                                ItemIcon(item: reward, size: 25)
                                Text(reward.name).font(.footnote.weight(.heavy))
                                Text(reward.kind.singular).font(.caption.weight(.bold)).foregroundStyle(mist)
                                Spacer()
                                if done { Image(systemName: "checkmark").foregroundStyle(mint).font(.caption.bold()) }
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel((done ? "Earned " : "Reward ") + reward.name + " " + reward.kind.singular.lowercased())
                        }
                        if locked {
                            Text("Clear Stage \(c.number - 1) to unlock").font(.footnote.bold()).foregroundStyle(mist)
                        } else if done || best > 0 {
                            Text((done ? "Cleared  ·  Replay  ·  " : "") + "Best \(best.formatted())")
                                .font(.footnote.bold()).foregroundStyle(color)
                        }
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    .padding(17).card(color, active: !done && current == c)
                }
                .disabled(locked)
                .accessibilityHint(locked ? "Locked" : "Play stage \(c.number)")
            }
        }
    }

    private var challenges: some View {
        Group {
            TimelineView(.periodic(from: .now, by: 60)) { tick in
                VStack(alignment: .leading, spacing: 13) {
                    HStack {
                        Text("Today").kicker(ice)
                        Spacer()
                        Text(tick.date, format: .dateTime.month().day()).font(.subheadline.bold()).foregroundStyle(mist)
                    }
                    course(.daily(tick.date), 0)
                }
            }
            Text("Daily wins   \(state.records.dailyClears)").font(.footnote.weight(.bold)).foregroundStyle(mist)
            HStack {
                Text("Courses").kicker()
                Spacer()
                Text("\(state.records.clearedStages) / \(Challenge.courses.count * 3) stages")
                    .font(.subheadline.bold()).foregroundStyle(mist)
            }.padding(.top, 8)
            ForEach(Array(Challenge.courses.enumerated()), id: \.element.id) { i, c in
                course(c, i + 1).id(c.courseID)
            }
        }
    }

    private var stats: some View {
        let r = state.records, a = r.total
        return Group {
            HStack(spacing: 8) {
                metric(a.runs.formatted(), "Runs", ice)
                metric(duration(a.seconds), "Play time", gold)
                metric(a.closeCalls.formatted(), "Close calls", lilac)
            }
            .padding(.vertical, 22).card()
            Text("Free play").kicker().padding(.top, 5)
            VStack(spacing: 15) {
                HStack { Text("Mode"); Spacer(); Text("Longest"); Text("Best").frame(width: 74, alignment: .trailing) }
                    .foregroundStyle(mist).font(.caption.bold())
                ForEach(Mode.allCases) { m in
                    let s = r.stats(m)
                    HStack {
                        Image(systemName: m.symbol).foregroundStyle(m.tint).frame(width: 24)
                        Text(m.title)
                        Spacer()
                        Text(duration(s.longest)).foregroundStyle(mist)
                        Text(s.best.formatted()).frame(width: 74, alignment: .trailing)
                    }.font(.subheadline.weight(.heavy)).monospacedDigit()
                }
            }.padding(17).card()
            Text("Achievements   \(r.badges.count) / \(Badge.allCases.count)").kicker().padding(.top, 6)
            ForEach(Badge.allCases) { b in
                let unlocked = b.earned(r)
                let p = b.progress(r)
                HStack(spacing: 13) {
                    Image(systemName: b.symbol).font(.title3).frame(width: 42, height: 42)
                        .foregroundStyle(unlocked ? gold : mist)
                        .background((unlocked ? gold : mist).opacity(0.11), in: Circle())
                    VStack(alignment: .leading, spacing: 4) {
                        Text(b.title).font(.headline.weight(.heavy))
                        Text(b.goal).font(.footnote.weight(.semibold)).foregroundStyle(mist)
                    }
                    Spacer(minLength: 0)
                    if unlocked {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(gold).accessibilityLabel("Earned")
                    } else {
                        Text("\(p.value)/\(p.target)").font(.footnote.bold()).foregroundStyle(mist)
                    }
                }.padding(14).card()
            }
        }
    }

    private func duration(_ seconds: Double) -> String {
        let n = Int(seconds)
        return n >= 3600 ? "\(n / 3600)h \(n % 3600 / 60)m" : String(format: "%d:%02d", n / 60, n % 60)
    }

    private func metric(_ value: String, _ title: String, _ tint: Color) -> some View {
        VStack(spacing: 6) {
            Text(value).font(.system(size: 24, weight: .black, design: .rounded)).foregroundStyle(tint)
                .lineLimit(1).minimumScaleFactor(0.56)
            Text(title).font(.footnote.bold()).foregroundStyle(mist)
        }.frame(maxWidth: .infinity)
    }

    private func pause(_ h: CGFloat, _ pad: CGFloat) -> some View {
        ZStack {
            ink.opacity(0.91)
            VStack(spacing: 22) {
                Text(state.plan.challenge?.title ?? state.plan.mode.title).kicker(state.plan.mode.tint)
                Text("Paused").font(.system(size: 52, weight: .black, design: .rounded))
                if let c = state.plan.challenge {
                    Text(c.detail).foregroundStyle(mist).multilineTextAlignment(.center)
                }
                action("Continue", "play.fill") { state.scene?.resume() }
                HStack {
                    sound
                    Spacer()
                    Button { state.scene?.endRun() } label: {
                        Text("End run").font(.headline.weight(.heavy))
                            .foregroundStyle(coral).padding(.horizontal, 12).frame(height: 48)
                    }
                }
            }.padding(.horizontal, pad + 16)
        }
    }

    private func results(_ result: RunResult, _ h: CGFloat, _ pad: CGFloat) -> some View {
        let run = result.summary, plan = run.plan
        let won = run.finish == .cleared
        let next = won ? plan.challenge?.next : nil
        let gap: CGFloat = h < 730 ? 8 : (result.newReward == nil ? 17 : 12)
        return VStack(spacing: gap) {
            HStack {
                circle("chart.bar.fill", "Stats") { state.page = .stats }
                Spacer()
                Text(plan.challenge?.title ?? plan.mode.title).kicker(plan.mode.tint)
                    .lineLimit(1).minimumScaleFactor(0.68)
                Spacer()
                sound
            }
            Spacer(minLength: 0)
            VStack(spacing: 9) {
                if result.newBest {
                    Label("New best!", systemImage: "crown.fill").foregroundStyle(gold)
                        .font(.system(size: 25, weight: .black, design: .rounded))
                        .rotationEffect(.degrees(-4))
                } else {
                    Text("Best \(result.best.formatted())").font(.headline.bold()).foregroundStyle(gold)
                }
                Text(run.score.formatted())
                    .font(.system(size: min(104, h * 0.119), weight: .black, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.44)
                    .shadow(color: .blue.opacity(0.5), radius: 0, y: 4)
                    .accessibilityLabel("Score \(run.score)")
                Text(won && next != nil ? "Stage cleared!" : run.finish.explanation).font(.title3.weight(.heavy)).foregroundStyle(won ? mint : .white)
                if let progress = run.goalProgress { Text(progress).kicker(ice) }
            }
            if let reward = result.newReward {
                UnlockCard(state: state, item: reward, compact: h < 730)
            } else if !run.rules.isEmpty {
                HStack(spacing: -11) {
                    ForEach(run.rules, id: \.rawValue) { rule in
                        Image(uiImage: UIImage(cgImage: Art.token(rule).cgImage()))
                            .resizable().frame(width: 56, height: 56).accessibilityLabel(rule.title)
                    }
                }.frame(height: 35)
            }
            Text(Rule.runName(for: run.rules))
                .font(.system(size: 19, weight: .heavy, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.68)
            Text("\(duration(run.time))  ·  \(run.closeCalls) close \(run.closeCalls == 1 ? "call" : "calls")")
                .font(.subheadline.bold()).foregroundStyle(mist)
            if let first = result.newBadges.first {
                Button { state.page = .stats } label: {
                    Label("Earned \(first.title)" + (result.newBadges.count > 1 ? "  +\(result.newBadges.count - 1)" : ""),
                          systemImage: first.symbol)
                        .font(.subheadline.bold()).foregroundStyle(gold)
                        .padding(.horizontal, 14).frame(minHeight: 43).card(gold, active: true)
                }
            }
            Spacer(minLength: 0)
            if let next {
                action("Play Stage \(next.number)", "play.fill", next.mode.tint) {
                    state.start(RunPlan(course: next))
                }
            } else {
                action(plan.challenge == nil ? "Play again" : (won ? "Replay stage" : "Retry stage"), "arrow.clockwise") {
                    state.start(plan.challenge == nil ? RunPlan(mode: plan.mode) : plan)
                }
            }
            HStack {
                Button(plan.challenge == nil ? "Same seed" : "Stages") {
                    if let c = plan.challenge { state.page = .stages(c.stage(1)) }
                    else { state.start(plan) }
                }.frame(maxWidth: .infinity, minHeight: 46)
                Button("Home", action: state.home).frame(maxWidth: .infinity, minHeight: 46)
            }
            .font(.headline.weight(.heavy)).foregroundStyle(ice)
        }
        .padding(.horizontal, pad).padding(.top, h * 0.08).padding(.bottom, h * 0.055)
    }
}
