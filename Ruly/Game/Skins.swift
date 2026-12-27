import SwiftUI

struct ItemIcon: View {
    let item: Cosmetic
    let size: CGFloat

    var body: some View {
        Image(uiImage: CosmeticArt.thumbnail(item))
            .resizable().scaledToFit()
            .frame(width: item.kind == .ball ? size : size * 1.48, height: size)
            .shadow(color: Color(uiColor: Palette.hex(item.primary, 0.33)), radius: size * 0.12)
            .accessibilityHidden(true)
    }
}

struct Skins: View {
    @ObservedObject var state: MenuState
    let height: CGFloat
    let pad: CGFloat
    @State private var focus: Cosmetic
    @State private var ownedOnly = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var raised = false

    init(state: MenuState, height: CGFloat, pad: CGFloat) {
        self.state = state
        self.height = height
        self.pad = pad
        _focus = State(initialValue: state.skinOrigin ?? state.records.equipped(.ball))
    }

    private var ball: Cosmetic { focus.kind == .ball ? focus : state.records.equipped(.ball) }
    private var trail: Cosmetic { focus.kind == .trail ? focus : state.records.equipped(.trail) }
    private var compact: Bool { height < 740 }
    private var isEquipped: Bool { state.records.equipped(focus.kind).id == focus.id }
    private var owned: Bool { state.records.owns(focus) }
    private var accent: Color { Color(uiColor: Palette.hex(focus.primary)) }

    var body: some View {
        VStack(spacing: compact ? 10 : 15) {
            hero.padding(.horizontal, pad)
            HStack(spacing: 8) {
                ForEach(Cosmetic.Kind.allCases, id: \.self) { kind in
                    let active = kind == focus.kind
                    Button {
                        if !active { focus = state.records.equipped(kind) }
                    } label: {
                        Text(kind.rawValue).font(.headline.weight(.heavy))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(active ? ink : mist)
                            .background(active ? ice : Color.white.opacity(0.075), in: Capsule())
                    }
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
                Button {
                    ownedOnly.toggle()
                    if ownedOnly && !owned { focus = state.records.equipped(focus.kind) }
                } label: {
                    Image(systemName: ownedOnly ? "checkmark.circle.fill" : "line.3.horizontal.decrease")
                        .font(.headline.weight(.bold))
                        .frame(width: 44, height: 44)
                        .foregroundStyle(ownedOnly ? ink : mist)
                        .background(ownedOnly ? mint : Color.white.opacity(0.075), in: Circle())
                }
                .accessibilityLabel(ownedOnly ? "Show all items" : "Show unlocked only")
            }.padding(.horizontal, pad)
            TimelineView(.periodic(from: .now, by: 60)) { clock in
                let inventory = state.records.inventory(on: clock.date).filter { $0.kind == focus.kind }
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 11) {
                        shelf("Collection", items: inventory.filter { !$0.isDaily })
                        shelf("Daily editions", items: inventory.filter(\.isDaily))
                    }
                    .padding(.horizontal, pad)
                    .padding(.bottom, 55)
                }
                .id(focus.kind.rawValue + (ownedOnly ? "-owned" : ""))
                .onChange(of: inventory.map(\.id)) { _, ids in
                    if !ids.contains(focus.id) { focus = state.records.equipped(focus.kind) }
                }
            }
        }
        .onAppear { if !reduced { raised = true } }
    }

    private var hero: some View {
        VStack(spacing: 0) {
            ZStack {
                RadialGradient(colors: [accent.opacity(0.22), .clear], center: UnitPoint(x: 0.65, y: 0.52),
                               startRadius: 4, endRadius: 140)
                Image(uiImage: CosmeticArt.preview(ball: ball, trail: trail)).resizable().scaledToFit()
                    .offset(y: raised && !reduced ? -4 : 4)
                    .animation(reduced ? nil : .easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: raised)
                    .accessibilityHidden(true)
            }
            .frame(height: compact ? 85 : 116)
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(focus.name).font(.title3.weight(.black))
                        .lineLimit(1).minimumScaleFactor(0.75)
                    if let c = focus.source {
                        Text("\(c.name) · Stage \(c.number)")
                            .font(.footnote.weight(.bold)).foregroundStyle(mist)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("Starter \(focus.kind.singular.lowercased())")
                            .font(.footnote.weight(.bold)).foregroundStyle(mist)
                    }
                }
                Spacer(minLength: 0)
                Button {
                    if owned { state.equip(focus) }
                    else if let c = focus.source {
                        state.skinOrigin = focus
                        state.page = .stages(c.stage(1))
                    }
                } label: {
                    HStack(spacing: 5) {
                        if !owned || isEquipped {
                            Image(systemName: owned ? "checkmark" : "lock.fill").font(.caption.bold())
                        }
                        Text(owned ? (isEquipped ? "Equipped" : "Equip") : "View stages")
                            .font(.subheadline.weight(.heavy))
                    }
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(isEquipped ? mint : ink)
                    .padding(.horizontal, 13).frame(minHeight: 44)
                    .background(isEquipped ? mint.opacity(0.13) : accent, in: Capsule())
                }
                .disabled(isEquipped)
                .accessibilityLabel(owned ? (isEquipped ? "Equipped" : "Equip") : "View stages")
            }
            .padding(.horizontal, 15).padding(.bottom, 13)
        }
        .background(ink.opacity(0.67), in: RoundedRectangle(cornerRadius: 24))
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(accent.opacity(0.42)))
    }

    @ViewBuilder
    private func shelf(_ title: String, items: [Cosmetic]) -> some View {
        let unlocked = items.filter(state.records.owns)
        let shown = ownedOnly ? unlocked : items
        if !shown.isEmpty {
            Section {
                ForEach(shown) { item in
                    tile(item)
                }
            } header: {
                HStack {
                    Text(title).kicker()
                    Spacer()
                    Text("\(unlocked.count) / \(items.count)").font(.subheadline.weight(.heavy)).foregroundStyle(mist)
                }.padding(.top, 4)
            }
        }
    }

    private func tile(_ item: Cosmetic) -> some View {
        let selected = item.id == focus.id
        let equipped = item.id == state.records.equipped(item.kind).id
        let locked = !state.records.owns(item)
        let tint = Color(uiColor: Palette.hex(item.primary))
        return Button {
            focus = item
        } label: {
            VStack(spacing: 5) {
                ItemIcon(item: item, size: compact ? 37 : 45)
                Text(item.name).font(.system(size: 13, weight: .heavy, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.7)
                if let stamp = item.dateLabel {
                    Text(stamp).font(.caption2.bold()).foregroundStyle(mist)
                }
            }
            .padding(.horizontal, 3).padding(.top, 15).padding(.bottom, 11)
            .frame(maxWidth: .infinity)
            .background(selected ? tint.opacity(0.15) : Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 17))
            .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(selected ? tint : .white.opacity(0.12), lineWidth: selected ? 2 : 1))
            .overlay(alignment: .topTrailing) {
                if locked || equipped {
                    Image(systemName: locked ? "lock.fill" : "checkmark.circle.fill")
                        .font(.system(size: locked ? 11 : 15, weight: .bold))
                        .foregroundStyle(locked ? mist.opacity(0.8) : mint).padding(8)
                }
            }
        }
        .accessibilityLabel(item.name + (item.dateLabel.map { ", " + $0 } ?? ""))
        .accessibilityValue(locked ? "Locked" : (equipped ? "Equipped" : "Unlocked"))
        .accessibilityHint("Preview this " + item.kind.singular.lowercased())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct UnlockCard: View {
    @ObservedObject var state: MenuState
    let item: Cosmetic
    let compact: Bool
    @State private var revealed = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let used = state.records.equipped(item.kind).id == item.id
        let tint = Color(uiColor: Palette.hex(item.primary))
        return Button { state.equip(item) } label: {
            HStack(spacing: 10) {
                ItemIcon(item: item, size: compact ? 34 : 46)
                    .scaleEffect(revealed || reduced ? 1 : 0.45)
                VStack(alignment: .leading, spacing: 4) {
                    Text("New \(item.kind.singular.lowercased())").kicker(tint)
                    Text(item.name).font(.headline.weight(.black)).lineLimit(1).minimumScaleFactor(0.72)
                }
                Spacer(minLength: 0)
                Text(used ? "Equipped ✓" : "Equip")
                    .font(.subheadline.weight(.heavy)).foregroundStyle(ink)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(used ? mint : tint, in: Capsule())
            }
            .padding(.horizontal, 14).padding(.vertical, compact ? 7 : 13)
            .card(tint, active: true)
        }
        .disabled(used)
        .accessibilityLabel((used ? "Equipped " : "Equip ") + item.name + " " + item.kind.singular.lowercased())
        .onAppear { withAnimation(reduced ? nil : .spring(duration: 0.6, bounce: 0.4)) { revealed = true } }
    }
}
