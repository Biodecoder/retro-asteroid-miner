import AppKit
import AVFoundation
import SpriteKit
import SwiftUI

private enum HUDIcon: String {
    case score = "ui_score"
    case ore = "resource_gold"
    case wave = "ui_wave"
    case lives = "ui_heart"
    case best = "resource_rare_gem"
    case hull = "pickup_shield"
    case boost = "pickup_afterburner"
    case boss = "enemy_tank"
}

private enum HUDImageCache {
    private static var cache: [String: NSImage] = [:]

    static func image(named name: String) -> NSImage? {
        if let cached = cache[name] {
            return cached
        }

        let resourceURL = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Assets/Sprites")
            ?? Bundle.main.url(forResource: name, withExtension: "png")

        guard let resourceURL, let image = NSImage(contentsOf: resourceURL) else {
            return nil
        }

        cache[name] = image
        return image
    }
}

private struct PixelHUDIconView: View {
    let icon: HUDIcon
    let size: CGFloat

    var body: some View {
        PixelSpriteView(imageName: icon.rawValue, size: size)
    }
}

private struct PixelSpriteView: View {
    let imageName: String
    let size: CGFloat

    var body: some View {
        Group {
            if let image = HUDImageCache.image(named: imageName) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.none)
                    .antialiased(false)
            } else {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(.white.opacity(0.14))
            }
        }
        .frame(width: size, height: size)
    }
}

private struct ShopCycleGeometry {
    var mounts: [EquipmentSlot: CGRect] = [:]
    var cards: [EquipmentBlueprintID: CGRect] = [:]
}

private struct ShopCyclePreferenceKey: PreferenceKey {
    static var defaultValue = ShopCycleGeometry()

    static func reduce(value: inout ShopCycleGeometry, nextValue: () -> ShopCycleGeometry) {
        let next = nextValue()
        value.mounts.merge(next.mounts, uniquingKeysWith: { _, new in new })
        value.cards.merge(next.cards, uniquingKeysWith: { _, new in new })
    }
}

private struct TravelStreakView: View {
    let from: CGPoint
    let to: CGPoint
    let color: Color
    let progress: CGFloat

    var body: some View {
        let clamped = min(max(progress, 0), 1)
        let tailProgress = max(0, clamped - 0.24)
        let head = point(at: clamped)
        let tail = point(at: tailProgress)

        ZStack {
            Path { path in
                path.move(to: from)
                path.addLine(to: to)
            }
            .stroke(
                color.opacity(0.16),
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 4])
            )

            Path { path in
                path.move(to: tail)
                path.addLine(to: head)
            }
            .stroke(
                color.opacity(0.82),
                style: StrokeStyle(lineWidth: 3.2, lineCap: .round)
            )
            .blur(radius: 0.6)

            Circle()
                .fill(color.opacity(0.95))
                .frame(width: 9, height: 9)
                .overlay(
                    Circle()
                        .stroke(color.opacity(0.55), lineWidth: 3)
                        .blur(radius: 2)
                )
                .position(head)
        }
        .compositingGroup()
        .allowsHitTesting(false)
    }

    private func point(at progress: CGFloat) -> CGPoint {
        CGPoint(
            x: from.x + (to.x - from.x) * progress,
            y: from.y + (to.y - from.y) * progress
        )
    }
}

private enum HangarUISoundPlayer {
    private static var swapPlayer: AVAudioPlayer?

    static func playSwapCue() {
        do {
            let player = try preparedSwapPlayer()
            player.currentTime = 0
            player.play()
        } catch {
            NSSound.beep()
        }
    }

    private static func preparedSwapPlayer() throws -> AVAudioPlayer {
        if let swapPlayer {
            return swapPlayer
        }

        let resourceURL = Bundle.main.url(forResource: "sfx_hangar_swap", withExtension: "wav", subdirectory: "Assets/Audio")
            ?? Bundle.main.url(forResource: "sfx_hangar_swap", withExtension: "wav")

        guard let resourceURL else {
            throw NSError(domain: "HangarUISoundPlayer", code: 1)
        }

        let player = try AVAudioPlayer(contentsOf: resourceURL)
        player.volume = 0.58
        player.prepareToPlay()
        swapPlayer = player
        return player
    }
}

struct GameRootView: View {
    @ObservedObject var viewModel: GameViewModel
    @State private var selectedHangarSlot: EquipmentSlot?
    @State private var cycledBlueprintID: EquipmentBlueprintID?
    @State private var isCyclingBlueprintCard = false
    @State private var cycleTravelProgress: CGFloat = 0
    @State private var cycleBlueprintResetTask: DispatchWorkItem?

    var body: some View {
        ZStack {
            SpriteView(scene: viewModel.scene, options: [.ignoresSiblingOrder])
                .ignoresSafeArea()

            LinearGradient(
                colors: [
                    Color(red: 0.02, green: 0.06, blue: 0.14).opacity(0.08),
                    .clear,
                    Color(red: 0.02, green: 0.01, blue: 0.06).opacity(0.16),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 10) {
                topPanels
                if let bossName = viewModel.bossName, viewModel.bossHull > 0 {
                    bossPanel(name: bossName)
                }
                Spacer()
                bottomStrip
            }
            .padding(16)

            GeometryReader { proxy in
                overlayPanel(in: proxy.size)
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .center)
            }

            InputBridgeView(
                onKeyDown: { viewModel.handleKeyDown($0) },
                onKeyUp: { viewModel.handleKeyUp($0) }
            )
            .allowsHitTesting(false)
        }
        .background(Color.black)
        .onChange(of: viewModel.phase) { _, newPhase in
            guard newPhase == .shop else {
                resetCycleAnimationState()
                return
            }
            if selectedHangarSlot == nil {
                selectedHangarSlot = defaultHangarSelection()
            }
        }
    }

    private var topPanels: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                Text(viewModel.sectorName.uppercased())
                    .font(.system(size: 19, weight: .black, design: .monospaced))
                    .foregroundStyle(Color(red: 0.77, green: 0.96, blue: 1.0))

                HStack(spacing: 8) {
                    tag("Threat \(viewModel.threatLabel)", tint: Color(red: 1.0, green: 0.72, blue: 0.32))
                    tag("Combo x\(viewModel.comboMultiplier)", tint: Color(red: 0.35, green: 0.94, blue: 0.9))
                    tag("Shields \(viewModel.shieldCharges)", tint: Color(red: 0.55, green: 0.82, blue: 1.0))
                }

                Text(viewModel.statusMessage)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(panelBackground(accent: Color(red: 0.25, green: 0.88, blue: 0.98)))

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    statTile(icon: .score, title: "Score", value: "\(viewModel.score)", tint: Color(red: 1.0, green: 0.67, blue: 0.28))
                    statTile(icon: .ore, title: "Ore", value: "\(viewModel.ore)", tint: Color(red: 0.98, green: 0.83, blue: 0.36))
                    statTile(icon: .wave, title: "Wave", value: "\(viewModel.wave)", tint: Color(red: 0.49, green: 0.95, blue: 1.0))
                    statTile(icon: .lives, title: "Lives", value: "\(viewModel.lives)", tint: Color(red: 1.0, green: 0.46, blue: 0.38))
                    statTile(icon: .best, title: "Best", value: "\(viewModel.bestScore)", tint: Color(red: 0.94, green: 0.56, blue: 1.0))
                }

                VStack(alignment: .leading, spacing: 6) {
                    metricRow(
                        icon: .hull,
                        title: "Hull",
                        value: "\(viewModel.hull)/\(viewModel.maxHull)",
                        progress: Double(viewModel.hull) / Double(max(1, viewModel.maxHull)),
                        tint: Color(red: 0.27, green: 0.93, blue: 0.98)
                    )
                    metricRow(
                        icon: .boost,
                        title: "Boost",
                        value: "\(Int(viewModel.boostEnergy * 100))%",
                        progress: viewModel.boostEnergy,
                        tint: Color(red: 1.0, green: 0.68, blue: 0.2)
                    )
                }
            }
            .padding(14)
            .background(panelBackground(accent: Color(red: 1.0, green: 0.7, blue: 0.28)))
        }
    }

    private var bottomStrip: some View {
        HStack(spacing: 10) {
            tag("Peak Combo x\(viewModel.peakCombo)", tint: Color(red: 0.31, green: 0.94, blue: 0.86))
            tag("Unlock Tier \(viewModel.unlockTier)", tint: Color(red: 0.93, green: 0.78, blue: 0.39))
            tag("A/D turn  W thrust  S brake  Shift boost  M pulse", tint: .white.opacity(0.75))
            Spacer()
        }
    }

    private func bossPanel(name: String) -> some View {
        HStack(spacing: 12) {
            PixelHUDIconView(icon: .boss, size: 30)

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(name)
                        .font(.system(size: 14, weight: .black, design: .monospaced))
                        .foregroundStyle(.white)
                    Spacer()
                    if viewModel.bossPhase > 0 {
                        tag("P\(viewModel.bossPhase)", tint: Color(red: 1.0, green: 0.56, blue: 0.3))
                    }
                    Text("\(viewModel.bossHull)/\(max(1, viewModel.bossMaxHull))")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.84))
                }

                pixelMeter(
                    progress: viewModel.bossMaxHull == 0 ? 0 : Double(viewModel.bossHull) / Double(viewModel.bossMaxHull),
                    tint: Color(red: 1.0, green: 0.45, blue: 0.34),
                    segments: 20
                )
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(panelBackground(accent: Color(red: 1.0, green: 0.48, blue: 0.36)))
    }

    @ViewBuilder
    private func overlayPanel(in size: CGSize) -> some View {
        switch viewModel.phase {
        case .ready:
            readyPanel
        case .shop:
            shopPanel(in: size)
        case .gameOver:
            gameOverPanel
        case .running:
            EmptyView()
        }
    }

    private var readyPanel: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("RETRO ASTEROID MINER")
                .font(.system(size: 42, weight: .black, design: .monospaced))
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            Color(red: 0.94, green: 0.99, blue: 1.0),
                            Color(red: 0.57, green: 0.98, blue: 0.91),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )

            Text("Strip crystal belts, punch through pirate swarms, and turn every sector into upgrade fuel.")
                .font(.system(size: 17, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.82))
                .frame(maxWidth: 620, alignment: .leading)

            HStack(spacing: 8) {
                tag("Afterburner", tint: Color(red: 1.0, green: 0.66, blue: 0.25))
                tag("Shield Salvage", tint: Color(red: 0.5, green: 0.85, blue: 1.0))
                tag("Foreman Waves", tint: Color(red: 1.0, green: 0.45, blue: 0.35))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("A / D rotate   W thrust   S brake   Shift boost")
                Text("Space fire   M mining pulse   R relaunch")
                Text("Between waves: 1-8 buy upgrades, Space launch")
            }
            .font(.system(size: 14, weight: .medium, design: .monospaced))
            .foregroundStyle(.white.opacity(0.74))

            HStack(alignment: .top, spacing: 14) {
                resourceLegendSection
                leaderboardSection(compact: true)
            }

            Button("Launch Sector 01") {
                viewModel.startOrRestart()
            }
            .keyboardShortcut(.space, modifiers: [])
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.3, green: 0.92, blue: 0.95))
        }
        .frame(maxWidth: 760, alignment: .leading)
        .padding(28)
        .background(overlayBackground(accent: Color(red: 0.24, green: 0.9, blue: 0.98)))
        .shadow(color: Color.black.opacity(0.35), radius: 28, x: 0, y: 12)
    }

    private func shopPanel(in size: CGSize) -> some View {
        let nextDescriptor = SectorSystem.descriptor(for: viewModel.wave + 1)
        let cap = UpgradeSystem.maxRunLevel(unlockTier: viewModel.unlockTier)
        let availableWidth = max(320, size.width - 28)
        let availableHeight = max(320, size.height - 28)
        let usesCompactLayout = availableWidth < 1120
        let panelWidth = min(1140, availableWidth)

        return ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("HANGAR WINDOW")
                            .font(.system(size: 34, weight: .black, design: .monospaced))
                        Text("Next sector: \(nextDescriptor.name)  •  Threat \(nextDescriptor.threat)")
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 6) {
                        tag("Ore \(viewModel.ore)", tint: Color(red: 0.95, green: 0.77, blue: 0.32))
                        HStack(spacing: 8) {
                            tag("Cargo \(viewModel.cargo.totalMaterialUnits)", tint: Color(red: 0.46, green: 0.9, blue: 1.0))
                            tag("Tier \(viewModel.unlockTier) cap Lv\(cap)", tint: Color(red: 0.31, green: 0.94, blue: 0.86))
                        }
                    }
                }

                Group {
                    if usesCompactLayout {
                        VStack(alignment: .leading, spacing: 16) {
                            upgradeBaySection(cap: cap, usesCompactLayout: true)
                            forgeBaySection
                        }
                    } else {
                        HStack(alignment: .top, spacing: 16) {
                            upgradeBaySection(cap: cap, usesCompactLayout: false)
                                .frame(maxWidth: .infinity, alignment: .topLeading)

                            forgeBaySection
                                .frame(width: 380, alignment: .topLeading)
                        }
                    }
                }

                HStack(alignment: .center) {
                    Text("Use 1-8 to buy upgrades. Forge Bay builds from cargo. Space launches the next sector once the hangar clamps cycle.")
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.72))
                    Spacer(minLength: 12)
                    Button("Launch \(nextDescriptor.name)") {
                        viewModel.launchNextWaveIfPossible()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 1.0, green: 0.7, blue: 0.28))
                }
            }
            .frame(maxWidth: panelWidth, alignment: .leading)
            .padding(26)
        }
        .coordinateSpace(name: "shopPanelSpace")
        .overlayPreferenceValue(ShopCyclePreferenceKey.self) { geometry in
            if
                isCyclingBlueprintCard,
                let cycledBlueprintID,
                let mountRect = geometry.mounts[EquipmentSystem.definition(for: cycledBlueprintID).slot],
                let cardRect = geometry.cards[cycledBlueprintID]
            {
                TravelStreakView(
                    from: CGPoint(x: mountRect.midX, y: mountRect.midY),
                    to: CGPoint(x: cardRect.midX, y: cardRect.midY),
                    color: slotAccent(EquipmentSystem.definition(for: cycledBlueprintID).slot),
                    progress: cycleTravelProgress
                )
            }
        }
        .frame(width: panelWidth, height: min(availableHeight, 900), alignment: .top)
        .background(overlayBackground(accent: Color(red: 1.0, green: 0.72, blue: 0.28)))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: Color.black.opacity(0.35), radius: 26, x: 0, y: 12)
    }

    private func upgradeBaySection(cap: Int, usesCompactLayout: Bool) -> some View {
        let columns = usesCompactLayout
            ? [GridItem(.flexible())]
            : [GridItem(.flexible()), GridItem(.flexible())]

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("UPGRADE BAY")
                    .font(.system(size: 18, weight: .black, design: .monospaced))
                Spacer()
                Text("Keys 1-8")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.65))
            }

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(UpgradeSystem.allDefinitions, id: \.id) { definition in
                    let level = viewModel.upgrades.level(for: definition.id)
                    let isCapped = level >= cap
                    let cost = UpgradeSystem.cost(for: definition.id, currentLevel: level)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            tag(definition.id.keyLabel, tint: Color(red: 0.44, green: 0.96, blue: 1.0))
                            Spacer()
                            Text(isCapped ? "MAX" : "\(cost) ore")
                                .font(.system(size: 15, weight: .bold, design: .monospaced))
                                .foregroundStyle(isCapped ? .green : .white.opacity(0.92))
                        }

                        Text(definition.name)
                            .font(.system(size: 20, weight: .black, design: .monospaced))

                        Text(definition.description)
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.72))
                            .frame(maxWidth: .infinity, alignment: .leading)

                        metricRow(
                            title: "Level",
                            value: "\(level)",
                            progress: Double(level) / Double(max(1, cap)),
                            tint: Color(red: 0.34, green: 0.9, blue: 0.96)
                        )
                    }
                    .padding(16)
                    .background(panelBackground(accent: isCapped ? .green : Color(red: 0.28, green: 0.84, blue: 0.95)))
                }
            }
        }
    }

    private var forgeBaySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("FORGE BAY")
                    .font(.system(size: 18, weight: .black, design: .monospaced))
                Spacer()
                if let selectedHangarSlot {
                    tag("Selected \(selectedHangarSlot.shortLabel)", tint: slotAccent(selectedHangarSlot))
                }
                tag("Archive \(viewModel.archivedBlueprints.count)", tint: Color(red: 0.95, green: 0.58, blue: 1.0))
                Text("Craft + Attach")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.65))
            }

                Text("Collect mineral cargo and salvage in combat, then bolt one module into each slot.")
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.72))

            if let selectedHangarSlot {
                let archivedMatches = viewModel.archivedBlueprintOptions(for: selectedHangarSlot)
                Text(
                    archivedMatches.isEmpty
                        ? "Click a mount to inspect it. No archived blueprints are ready for \(selectedHangarSlot.displayName.lowercased()) yet."
                        : archivedMatches.count == 1
                            ? "Clicking the ship mount bolts the archived \(selectedHangarSlot.displayName.lowercased()) module on immediately. Highlighted cards belong to that line."
                            : "Click the ship mount again to cycle through archived \(selectedHangarSlot.displayName.lowercased()) modules. Highlighted cards belong to that line."
                )
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.6))
            }

            hangarShipPreview

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(ResourceKind.allCases, id: \.self) { kind in
                    cargoChip(
                        imageName: kind.spriteName,
                        title: kind.shortLabel,
                        value: viewModel.cargo.count(for: kind),
                        tint: Color(red: 0.36, green: 0.88, blue: 1.0)
                    )
                }
                ForEach(SalvageKind.allCases, id: \.self) { kind in
                    cargoChip(
                        imageName: kind.spriteName,
                        title: kind.shortLabel,
                        value: viewModel.cargo.count(for: kind),
                        tint: Color(red: 1.0, green: 0.67, blue: 0.28)
                    )
                }
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(EquipmentSlot.allCases, id: \.self) { slot in
                    equipmentSlotCard(slot: slot)
                }
            }

            VStack(spacing: 8) {
                ForEach(EquipmentSystem.allBlueprints, id: \.id) { blueprint in
                    equipmentBlueprintCard(blueprint)
                }
            }
        }
    }

    private var hangarShipPreview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.black.opacity(0.32))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.white.opacity(0.06), lineWidth: 1)
                )

            ZStack {
                PixelSpriteView(imageName: "player_ship", size: 92)

                modulePreview(slot: .nose, x: 48, y: 0, size: 26)
                modulePreview(slot: .port, x: -6, y: 22, size: 22)
                modulePreview(slot: .starboard, x: -6, y: -22, size: 22)
                modulePreview(slot: .core, x: -4, y: 0, size: 24)
                modulePreview(slot: .hull, x: -28, y: 0, size: 26)
            }
        }
        .frame(height: 132)
    }

    private func modulePreview(slot: EquipmentSlot, x: CGFloat, y: CGFloat, size: CGFloat) -> some View {
        let accent = slotAccent(slot)
        let blueprint = viewModel.equippedBlueprint(for: slot)
        let isSelected = selectedHangarSlot == slot
        let isCycleTarget = blueprint?.id == cycledBlueprintID
        let level = viewModel.equippedBlueprintLevel(for: slot)

        let content = Button {
            handleHangarSlotTap(slot)
        } label: {
            ZStack {
                if isCycleTarget && isCyclingBlueprintCard {
                    Circle()
                        .stroke(accent.opacity(0.94), lineWidth: 2.4)
                        .frame(width: size + 20, height: size + 20)

                    Circle()
                        .fill(accent.opacity(0.18))
                        .frame(width: size + 16, height: size + 16)
                        .blur(radius: 4)
                }

                Circle()
                    .fill(accent.opacity(blueprint == nil ? 0.08 : isCycleTarget && isCyclingBlueprintCard ? 0.28 : 0.18))
                    .frame(width: size + 10, height: size + 10)
                    .overlay(
                        Circle().stroke(
                            accent.opacity(
                                isCycleTarget && isCyclingBlueprintCard ? 0.98 : isSelected ? 0.95 : 0.28
                            ),
                            lineWidth: isCycleTarget && isCyclingBlueprintCard ? 2.6 : isSelected ? 2 : 1
                        )
                    )

                if let blueprint {
                    modulePreviewDecor(slot: slot, level: level, accent: accent, size: size)
                    PixelSpriteView(imageName: blueprint.iconName, size: size + CGFloat(max(0, level - 1)) * 2)
                } else {
                    Text(slot.shortLabel.prefix(1))
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.35))
                }
            }
        }
        .buttonStyle(.plain)
        .scaleEffect(isCycleTarget && isCyclingBlueprintCard ? 1.12 : 1.0)
        .offset(x: x, y: y)
        .shadow(
            color: accent.opacity(
                isCycleTarget && isCyclingBlueprintCard ? 0.54 : isSelected ? 0.5 : 0.14
            ),
            radius: isCycleTarget && isCyclingBlueprintCard ? 14 : isSelected ? 8 : 0
        )
        .animation(.spring(response: 0.26, dampingFraction: 0.64), value: isCyclingBlueprintCard)
        .animation(.easeOut(duration: 0.16), value: cycledBlueprintID)

        if isCycleTarget && isCyclingBlueprintCard {
            return AnyView(
                content.background(
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: ShopCyclePreferenceKey.self,
                            value: ShopCycleGeometry(
                                mounts: [slot: proxy.frame(in: .named("shopPanelSpace"))],
                                cards: [:]
                            )
                        )
                    }
                )
            )
        }

        return AnyView(content)
    }

    private var gameOverPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("RUN OVER")
                .font(.system(size: 36, weight: .black, design: .monospaced))
            Text("Recovered from \(viewModel.sectorName) with \(viewModel.lastRunScore) score and peak combo x\(viewModel.peakCombo).")
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.8))

            HStack(spacing: 10) {
                tag("Best \(viewModel.bestScore)", tint: Color(red: 0.34, green: 0.94, blue: 0.9))
                tag("Unlock Tier \(viewModel.unlockTier)", tint: Color(red: 0.96, green: 0.77, blue: 0.34))
            }

            leaderboardSection(compact: false)

            Button("Relaunch") {
                viewModel.startOrRestart()
            }
            .keyboardShortcut("r", modifiers: [])
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.98, green: 0.5, blue: 0.34))
        }
        .frame(maxWidth: 700, alignment: .leading)
        .padding(26)
        .background(overlayBackground(accent: Color(red: 0.99, green: 0.47, blue: 0.34)))
        .shadow(color: Color.black.opacity(0.35), radius: 26, x: 0, y: 12)
    }

    private func cargoChip(imageName: String, title: String, value: Int, tint: Color) -> some View {
        HStack(spacing: 8) {
            PixelSpriteView(imageName: imageName, size: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(title.uppercased())
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.45))
                Text("\(value)")
                    .font(.system(size: 13, weight: .black, design: .monospaced))
                    .foregroundStyle(.white)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(tint.opacity(0.12))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(tint.opacity(0.28), lineWidth: 1))
        )
    }

    private var resourceLegendSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("MATERIAL INDEX")
                .font(.system(size: 14, weight: .black, design: .monospaced))
                .foregroundStyle(.white)

            Text("\(ResourceKind.allCases.count) ore types • \(SalvageKind.allCases.count) salvage types")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.65))

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(ResourceKind.allCases, id: \.self) { kind in
                    legendChip(imageName: kind.spriteName, title: kind.displayName, tint: Color(red: 0.36, green: 0.88, blue: 1.0))
                }
                ForEach(SalvageKind.allCases, id: \.self) { kind in
                    legendChip(imageName: kind.spriteName, title: kind.displayName, tint: Color(red: 1.0, green: 0.67, blue: 0.28))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(panelBackground(accent: Color(red: 0.42, green: 0.92, blue: 1.0)))
    }

    private func leaderboardSection(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 10) {
            Text("TOP 10 SCORES")
                .font(.system(size: compact ? 14 : 16, weight: .black, design: .monospaced))
                .foregroundStyle(.white)

            if viewModel.highScores.isEmpty {
                Text("No runs archived yet.")
                    .font(.system(size: compact ? 11 : 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.62))
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(viewModel.highScores.enumerated()), id: \.offset) { index, score in
                        HStack(spacing: 10) {
                            Text(String(format: "%02d", index + 1))
                                .font(.system(size: compact ? 11 : 12, weight: .black, design: .monospaced))
                                .foregroundStyle(Color(red: 1.0, green: 0.75, blue: 0.34))
                                .frame(width: compact ? 24 : 28, alignment: .leading)
                            Text("\(score)")
                                .font(.system(size: compact ? 12 : 13, weight: .black, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.9))
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: compact ? 230 : .infinity, alignment: .leading)
        .padding(compact ? 14 : 16)
        .background(panelBackground(accent: Color(red: 0.96, green: 0.67, blue: 0.33)))
    }

    private func legendChip(imageName: String, title: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            PixelSpriteView(imageName: imageName, size: 18)
            Text(title.uppercased())
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .foregroundStyle(.white.opacity(0.86))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(tint.opacity(0.12))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(tint.opacity(0.28), lineWidth: 1))
        )
    }

    private func equipmentSlotCard(slot: EquipmentSlot) -> some View {
        let blueprint = viewModel.equippedBlueprint(for: slot)
        let tint = slotAccent(slot)
        let isSelected = selectedHangarSlot == slot

        return Button {
            toggleSelectedHangarSlot(slot)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(slot.shortLabel)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))

                Text(blueprint?.name.uppercased() ?? "EMPTY")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint.opacity(isSelected ? 0.2 : 0.12))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(tint.opacity(isSelected ? 0.74 : 0.28), lineWidth: isSelected ? 1.8 : 1))
            )
        }
        .buttonStyle(.plain)
    }

    private func equipmentBlueprintCard(_ blueprint: EquipmentBlueprint) -> some View {
        let availability = viewModel.forgeAvailability(for: blueprint)
        let tint = slotAccent(blueprint.slot)
        let archived = viewModel.isBlueprintArchived(blueprint.id)
        let isCompatibleHighlight = archived && selectedHangarSlot == blueprint.slot
        let isCycleTarget = cycledBlueprintID == blueprint.id
        let lineLevel = viewModel.blueprintLevel(for: blueprint.id)
        let maxLineLevel = viewModel.maxBlueprintLevel(for: blueprint)
        let nextRecipeSummary = viewModel.nextRecipeSummary(for: blueprint)

        let content = VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                PixelSpriteView(imageName: blueprint.iconName, size: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(blueprint.name)
                        .font(.system(size: 13, weight: .black, design: .monospaced))
                        .foregroundStyle(.white)
                    Text("\(blueprint.slot.displayName) slot")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.45))
                }
                Spacer()
                if archived {
                    tag("ARCHIVED", tint: Color(red: 0.95, green: 0.58, blue: 1.0))
                }
                tag("Lv \(lineLevel)/\(maxLineLevel)", tint: Color(red: 0.35, green: 0.94, blue: 0.9))
                tag("T\(blueprint.unlockTier)", tint: tint)
            }

            Text(blueprint.summary)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.72))

            Text(nextRecipeSummary ?? "Line maxed for current unlock tier.")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.56))

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(availability.detailText)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(availability.canCraft ? .green.opacity(0.9) : .white.opacity(0.56))
                    .lineLimit(2)
                Spacer()
                Button(availability.buttonLabel) {
                    _ = viewModel.craftEquipment(blueprint.id)
                }
                .buttonStyle(.borderedProminent)
                .tint(tint)
                .disabled(!availability.canCraft)
            }
        }
        .padding(12)
        .background(panelBackground(accent: tint))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(
                    isCycleTarget
                        ? tint.opacity(isCyclingBlueprintCard ? 0.98 : 0.42)
                        : isCompatibleHighlight ? tint.opacity(0.92) : .clear,
                    lineWidth: isCycleTarget && isCyclingBlueprintCard ? 3 : 2
                )
        )
        .scaleEffect(isCycleTarget && isCyclingBlueprintCard ? 1.028 : 1.0)
        .shadow(
            color: isCycleTarget ? tint.opacity(isCyclingBlueprintCard ? 0.45 : 0.16) : .clear,
            radius: isCycleTarget && isCyclingBlueprintCard ? 18 : 0,
            x: 0,
            y: isCycleTarget && isCyclingBlueprintCard ? 8 : 0
        )
        .opacity(selectedHangarSlot == nil || selectedHangarSlot == blueprint.slot || !archived ? 1 : 0.82)
        .animation(.spring(response: 0.26, dampingFraction: 0.64), value: isCyclingBlueprintCard)
        .animation(.easeOut(duration: 0.16), value: cycledBlueprintID)

        if isCycleTarget && isCyclingBlueprintCard {
            return AnyView(
                content.background(
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: ShopCyclePreferenceKey.self,
                            value: ShopCycleGeometry(
                                mounts: [:],
                                cards: [blueprint.id: proxy.frame(in: .named("shopPanelSpace"))]
                            )
                        )
                    }
                )
            )
        }

        return AnyView(content)
    }

    private func modulePreviewDecor(slot: EquipmentSlot, level: Int, accent: Color, size: CGFloat) -> some View {
        return ZStack {
            if level >= 2 {
                Circle()
                    .stroke(accent.opacity(0.55), lineWidth: 1)
                    .frame(width: size + 12, height: size + 12)
            }

            if level >= 3 {
                Capsule(style: .continuous)
                    .fill(accent.opacity(0.2))
                    .frame(width: size + 18, height: 6)
                    .rotationEffect(.degrees(slot == .port || slot == .starboard ? 90 : 0))
            }

            switch slot {
            case .nose:
                Capsule(style: .continuous)
                    .fill(accent.opacity(0.82))
                    .frame(width: CGFloat(12 + level * 5), height: CGFloat(3 + level))
                    .offset(x: CGFloat(10 + level * 2))
            case .port:
                Capsule(style: .continuous)
                    .fill(accent.opacity(0.8))
                    .frame(width: CGFloat(8 + level * 3), height: 4)
                    .rotationEffect(.degrees(-25))
                    .offset(x: CGFloat(-6 - level), y: CGFloat(6 + level))
            case .starboard:
                Capsule(style: .continuous)
                    .fill(accent.opacity(0.8))
                    .frame(width: CGFloat(8 + level * 3), height: 4)
                    .rotationEffect(.degrees(25))
                    .offset(x: CGFloat(-6 - level), y: CGFloat(-6 - level))
            case .core:
                Circle()
                    .stroke(accent.opacity(0.85), lineWidth: CGFloat(level))
                    .frame(width: size + CGFloat(4 + level * 3), height: size + CGFloat(4 + level * 3))
            case .hull:
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(accent.opacity(0.88), lineWidth: CGFloat(level))
                    .frame(width: CGFloat(10 + level * 5), height: CGFloat(18 + level * 4))
                    .offset(x: -2)
            }
        }
    }

    private func toggleSelectedHangarSlot(_ slot: EquipmentSlot) {
        selectedHangarSlot = selectedHangarSlot == slot ? nil : slot
    }

    private func handleHangarSlotTap(_ slot: EquipmentSlot) {
        selectedHangarSlot = slot

        guard !viewModel.archivedBlueprintOptions(for: slot).isEmpty else {
            return
        }

        let result = viewModel.cycleArchivedBlueprint(for: slot)
        if case let .mounted(blueprintID, _) = result {
            triggerBlueprintCycleAnimation(for: blueprintID)
        }
    }

    private func triggerBlueprintCycleAnimation(for blueprintID: EquipmentBlueprintID) {
        cycleBlueprintResetTask?.cancel()
        cycledBlueprintID = blueprintID
        cycleTravelProgress = 0
        HangarUISoundPlayer.playSwapCue()

        withAnimation(.spring(response: 0.26, dampingFraction: 0.64)) {
            isCyclingBlueprintCard = true
        }
        withAnimation(.easeOut(duration: 0.34)) {
            cycleTravelProgress = 1
        }

        let workItem = DispatchWorkItem {
            withAnimation(.easeOut(duration: 0.22)) {
                isCyclingBlueprintCard = false
                cycledBlueprintID = nil
                cycleTravelProgress = 0
            }
        }
        cycleBlueprintResetTask = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42, execute: workItem)
    }

    private func resetCycleAnimationState() {
        cycleBlueprintResetTask?.cancel()
        cycleBlueprintResetTask = nil
        isCyclingBlueprintCard = false
        cycledBlueprintID = nil
        cycleTravelProgress = 0
    }

    private func defaultHangarSelection() -> EquipmentSlot? {
        if let archivedSlot = EquipmentSlot.allCases.first(where: { !viewModel.archivedBlueprintOptions(for: $0).isEmpty }) {
            return archivedSlot
        }
        return EquipmentSlot.allCases.first
    }

    private func slotAccent(_ slot: EquipmentSlot) -> Color {
        switch slot {
        case .nose:
            return Color(red: 0.45, green: 0.9, blue: 1.0)
        case .port:
            return Color(red: 0.4, green: 0.98, blue: 0.84)
        case .starboard:
            return Color(red: 1.0, green: 0.68, blue: 0.28)
        case .core:
            return Color(red: 0.95, green: 0.58, blue: 1.0)
        case .hull:
            return Color(red: 1.0, green: 0.45, blue: 0.35)
        }
    }

    private func panelBackground(accent: Color) -> some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color.black.opacity(0.4))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(accent.opacity(0.6), lineWidth: 1.2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .inset(by: 4)
                    .stroke(Color.white.opacity(0.06), lineWidth: 1)
            )
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                accent.opacity(0.16),
                                Color.white.opacity(0.02),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
    }

    private func overlayBackground(accent: Color) -> some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.black.opacity(0.72))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(accent.opacity(0.75), lineWidth: 1.4)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .inset(by: 5)
                    .stroke(Color.white.opacity(0.06), lineWidth: 1)
            )
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                accent.opacity(0.18),
                                Color.white.opacity(0.02),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
    }

    private func tag(_ title: String, tint: Color) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(tint.opacity(0.16))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(tint.opacity(0.55), lineWidth: 1))
            )
    }

    private func statTile(icon: HUDIcon, title: String, value: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            PixelHUDIconView(icon: icon, size: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(title.uppercased())
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.45))
                Text(value)
                    .font(.system(size: 17, weight: .black, design: .monospaced))
                    .foregroundStyle(.white)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(tint.opacity(0.12))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(tint.opacity(0.3), lineWidth: 1))
        )
    }

    private func metricRow(icon: HUDIcon? = nil, title: String, value: String, progress: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                HStack(spacing: 6) {
                    if let icon {
                        PixelHUDIconView(icon: icon, size: 16)
                    }
                    Text(title.uppercased())
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.45))
                }
                Spacer()
                Text(value)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.9))
            }
            pixelMeter(progress: progress, tint: tint)
        }
    }

    private func pixelMeter(progress: Double, tint: Color, segments: Int = 12) -> some View {
        let clamped = min(1.0, max(0.0, progress))
        let activeSegments = Int((clamped * Double(segments)).rounded(.toNearestOrAwayFromZero))

        return HStack(spacing: 3) {
            ForEach(0..<segments, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(index < activeSegments ? tint : Color.white.opacity(0.08))
                    .frame(maxWidth: .infinity, minHeight: 8, maxHeight: 8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .stroke(index < activeSegments ? tint.opacity(0.6) : Color.white.opacity(0.05), lineWidth: 0.8)
                    )
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.black.opacity(0.34))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(Color.white.opacity(0.05), lineWidth: 1))
        )
    }
}
