import SwiftUI

// MARK: - Reusable Riveted Military Armor Chassis (Olive Green #3E4B36 + Armor Steel #23292C)

struct RivetedArmorBackground: View {
    let cornerRadius: CGFloat
    var accentTopBand: Bool = true

    var body: some View {
        ZStack {
            // Outer tactical olive-green armored flange
            RoundedRectangle(cornerRadius: cornerRadius)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 78 / 255, green: 94 / 255, blue: 68 / 255).opacity(0.95),
                            TacticalPalette.oliveGreen.opacity(0.95),
                            Color(red: 42 / 255, green: 52 / 255, blue: 37 / 255).opacity(0.96)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .strokeBorder(Color(red: 118 / 255, green: 132 / 255, blue: 108 / 255).opacity(0.65), lineWidth: 1.4)
                )

            // Recessed dark armor-steel inner plate
            RoundedRectangle(cornerRadius: max(4, cornerRadius - 3))
                .fill(
                    LinearGradient(
                        colors: [
                            TacticalPalette.armorSteel.opacity(0.95),
                            TacticalPalette.steelDeep.opacity(0.96)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .padding(3.5)
                .overlay(
                    RoundedRectangle(cornerRadius: max(4, cornerRadius - 3))
                        .strokeBorder(Color.black.opacity(0.65), lineWidth: 1.2)
                        .padding(3.5)
                )

            if accentTopBand {
                VStack {
                    Rectangle()
                        .fill(TacticalPalette.desertSand.opacity(0.28))
                        .frame(height: 1.2)
                        .padding(.horizontal, 14)
                        .padding(.top, 4)
                    Spacer()
                }
            }

            // Four Machined Corner Bolt Rivets
            VStack {
                HStack {
                    armorBolt
                    Spacer()
                    armorBolt
                }
                Spacer()
                HStack {
                    armorBolt
                    Spacer()
                    armorBolt
                }
            }
            .padding(6.5)
        }
        .drawingGroup()
        .shadow(color: .black.opacity(0.58), radius: 8, x: 0, y: 3)
    }

    private var armorBolt: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [Color(white: 0.78), Color(white: 0.34), Color(white: 0.14)],
                    center: .topLeading,
                    startRadius: 0.5,
                    endRadius: 3.5
                )
            )
            .frame(width: 5.5, height: 5.5)
            .overlay(Circle().strokeBorder(Color.black.opacity(0.7), lineWidth: 0.7))
    }
}

// MARK: - Top Riveted Military Tactical HUD

struct TacticalHUDView: View {
    @ObservedObject var hudState: GameHUDState
    let isRegularLayout: Bool
    let onStageTap: () -> Void
    let onPauseToggle: () -> Void
    let onMuteToggle: () -> Void

    var body: some View {
        VStack(spacing: 5) {
            VStack(spacing: 5) {
                HStack(alignment: .center, spacing: isRegularLayout ? 16 : 8) {
                    leftTelemetryColumn
                        .frame(maxWidth: .infinity, alignment: .leading)

                    centerBossAlertClock
                        .frame(minWidth: isRegularLayout ? 176 : 104)

                    rightRadarAndActions
                }

                // Compact HQ INTEGRITY defense status strip
                hqIntegrityStrip
            }
            .padding(.horizontal, isRegularLayout ? 16 : 11)
            .padding(.vertical, isRegularLayout ? 9 : 7)
            .background(RivetedArmorBackground(cornerRadius: 12))

            if hudState.isBossActive {
                bossHealthBar
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: hudState.isBossActive)
    }

    // MARK: - HQ Integrity Warning Bar

    private var hqIntegrityStrip: some View {
        let ratio = max(0, min(1, CGFloat(hudState.hqHealth) / CGFloat(max(1, hudState.hqMaxHealth))))
        let isAlert = hudState.hqUnderAttackFlash || ratio < 0.45
        return HStack(spacing: 6) {
            HStack(spacing: 3) {
                Image(systemName: isAlert ? "exclamationmark.shield.fill" : "shield.lefthalf.filled")
                    .font(.system(size: isRegularLayout ? 10 : 8.5, weight: .black))
                Text("HQ INTEGRITY")
                    .font(.system(size: isRegularLayout ? 9.5 : 8, weight: .black, design: .monospaced))
                    .tracking(0.5)
            }
            .foregroundColor(isAlert ? Color(red: 1.0, green: 0.42, blue: 0.16) : TacticalPalette.desertSand)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(Color.black.opacity(0.75))
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(
                            LinearGradient(
                                colors: ratio < 0.35
                                    ? [TacticalPalette.fireRed, TacticalPalette.alertOrange]
                                    : (ratio < 0.65
                                        ? [TacticalPalette.alertOrange, Color.yellow]
                                        : [Color(red: 0.78, green: 0.64, blue: 0.22), Color(red: 0.96, green: 0.82, blue: 0.34)]),
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(2, geo.size.width * ratio))
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 2.5)
                        .strokeBorder(isAlert ? TacticalPalette.fireRed : TacticalPalette.steelBorder.opacity(0.7), lineWidth: 1)
                )
            }
            .frame(height: isRegularLayout ? 8 : 6.5)

            Text("\(Int(ratio * 100))%")
                .font(.system(size: isRegularLayout ? 9.5 : 8, weight: .black, design: .monospaced))
                .foregroundColor(isAlert ? Color(red: 1.0, green: 0.42, blue: 0.16) : TacticalPalette.hudCream)
                .frame(width: isRegularLayout ? 34 : 28, alignment: .trailing)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(
            RoundedRectangle(cornerRadius: 5)
                .fill(isAlert ? Color(red: 84 / 255, green: 20 / 255, blue: 12 / 255).opacity(0.75) : Color.black.opacity(0.32))
        )
    }

    // MARK: - Left Telemetry

    private var leftTelemetryColumn: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Button(action: onStageTap) {
                    HStack(spacing: 4) {
                        Text(hudState.stageName)
                            .font(.system(size: isRegularLayout ? 14 : 11, weight: .black, design: .monospaced))
                            .foregroundColor(TacticalPalette.desertSand)
                        if hudState.isDebugEnabled {
                            Text("DBG")
                                .font(.system(size: 8, weight: .black, design: .monospaced))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(TacticalPalette.alertOrange)
                                .foregroundColor(.white)
                                .cornerRadius(3)
                        }
                    }
                }
                .buttonStyle(.plain)

                Text("SCORE: \(hudState.formattedScore)")
                    .font(.system(size: isRegularLayout ? 13 : 10, weight: .bold, design: .monospaced))
                    .foregroundColor(TacticalPalette.hudCream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            HStack(spacing: 5) {
                Text("ARMOR")
                    .font(.system(size: isRegularLayout ? 10 : 8.5, weight: .heavy, design: .monospaced))
                    .foregroundColor(TacticalPalette.desertSand)

                GeometryReader { geo in
                    let pct = max(0, min(1, CGFloat(hudState.armor) / CGFloat(max(1, hudState.maxArmor))))
                    let isOvercharged = hudState.maxArmor > hudState.baseArmor
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.black.opacity(0.75))
                        RoundedRectangle(cornerRadius: 3)
                            .fill(
                                LinearGradient(
                                    colors: armorBarColors(ratio: pct, overcharged: isOvercharged),
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(2, geo.size.width * pct))
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .strokeBorder(isOvercharged ? TacticalPalette.medGreen : TacticalPalette.steelBorder, lineWidth: 1)
                    )
                }
                .frame(height: isRegularLayout ? 11 : 9)
                .frame(maxWidth: isRegularLayout ? 150 : 86)

                Text("\(hudState.armor)/\(hudState.maxArmor)")
                    .font(.system(size: isRegularLayout ? 10 : 8.5, weight: .bold, design: .monospaced))
                    .foregroundColor(hudState.armor <= 30 ? TacticalPalette.fireRed : TacticalPalette.hudCream)
                    .fixedSize()
            }

            HStack(spacing: isRegularLayout ? 7 : 4) {
                HStack(spacing: isRegularLayout ? 3.5 : 2) {
                    Text("BOMBS")
                        .font(.system(size: isRegularLayout ? 10 : 7.8, weight: .heavy, design: .monospaced))
                        .foregroundColor(TacticalPalette.desertSand)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    HStack(spacing: isRegularLayout ? 2.5 : 1.5) {
                        ForEach(0..<hudState.maxBombs, id: \.self) { idx in
                            Image(systemName: idx < hudState.bombs ? "flame.fill" : "flame")
                                .font(.system(size: isRegularLayout ? 11 : 8.0, weight: .bold))
                                .foregroundColor(idx < hudState.bombs ? TacticalPalette.alertOrange : Color.gray.opacity(0.35))
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }

                // Weapon Power Evolution Badge (WPN LV.1 / LV.2 / LV.3)
                weaponTierBadge
            }
            .minimumScaleFactor(0.8)
        }
    }

    private var weaponTierBadge: some View {
        let isMax = hudState.weaponLevel >= 3
        let isMid = hudState.weaponLevel == 2
        let bgCol: Color = isMax
            ? Color(red: 18 / 255, green: 84 / 255, blue: 122 / 255)
            : (isMid ? Color(red: 112 / 255, green: 68 / 255, blue: 16 / 255) : TacticalPalette.steelDeep)
        let borderCol: Color = isMax
            ? Color(red: 76 / 255, green: 214 / 255, blue: 255 / 255)
            : (isMid ? Color(red: 255 / 255, green: 196 / 255, blue: 62 / 255) : TacticalPalette.steelBorder)
        let textCol: Color = isMax
            ? Color(red: 186 / 255, green: 244 / 255, blue: 255 / 255)
            : (isMid ? Color(red: 255 / 255, green: 222 / 255, blue: 120 / 255) : TacticalPalette.hudCream)

        return HStack(spacing: 2) {
            Image(systemName: isMax ? "bolt.fill" : (isMid ? "sparkles" : "scope"))
                .font(.system(size: isRegularLayout ? 9.5 : 7.2, weight: .black))
            Text("WPN LV.\(hudState.weaponLevel)")
                .font(.system(size: isRegularLayout ? 9.5 : 7.5, weight: .black, design: .monospaced))
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .foregroundColor(textCol)
        .padding(.horizontal, isRegularLayout ? 6 : 4)
        .padding(.vertical, 2)
        .background(bgCol)
        .cornerRadius(4)
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(borderCol, lineWidth: 1.0))
    }

    private func armorBarColors(ratio: CGFloat, overcharged: Bool) -> [Color] {
        if ratio <= 0.30 {
            return [TacticalPalette.fireRed, TacticalPalette.alertOrange]
        }
        if overcharged {
            return [TacticalPalette.medGreen, Color(red: 0.42, green: 0.96, blue: 0.64)]
        }
        return [TacticalPalette.oliveGreen, TacticalPalette.medGreen]
    }

    // MARK: - Center Red Warning-Styled Boss Countdown

    private var centerBossAlertClock: some View {
        let isUrgent = !hudState.isBossActive && hudState.bossCountdown <= 10.0
        return VStack(spacing: 1) {
            HStack(spacing: 3) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: isRegularLayout ? 9 : 7.5, weight: .black))
                Text(hudState.isBossActive ? "BOSS ACTIVE" : "BOSS IN")
                    .font(.system(size: isRegularLayout ? 9.5 : 8, weight: .black, design: .monospaced))
                    .tracking(0.6)
            }
            .foregroundColor(Color(red: 1.0, green: 0.42, blue: 0.24))

            Text(hudState.isBossActive ? "ALERT" : hudState.formattedBossCountdown)
                .font(.system(size: isRegularLayout ? 19 : 15, weight: .black, design: .monospaced))
                .foregroundColor(isUrgent || hudState.isBossActive ? Color(red: 1.0, green: 0.28, blue: 0.18) : Color(red: 1.0, green: 0.88, blue: 0.80))
        }
        .padding(.horizontal, isRegularLayout ? 12 : 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(Color(red: 46 / 255, green: 14 / 255, blue: 12 / 255).opacity(0.95))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(
                            (isUrgent || hudState.isBossActive) ? TacticalPalette.fireRed : TacticalPalette.fireRed.opacity(0.75),
                            lineWidth: isUrgent ? 1.8 : 1.2
                        )
                )
        )
    }

    // MARK: - Right Mini Tactical Radar & Pause / Mute

    private var rightRadarAndActions: some View {
        HStack(spacing: isRegularLayout ? 10 : 6) {
            MiniRadarView(radarState: hudState.radarState, size: isRegularLayout ? 56 : 44, isFrostStage: hudState.isFrostStage)

            VStack(spacing: 5) {
                Button(action: onPauseToggle) {
                    Image(systemName: hudState.outcome == .paused ? "play.fill" : "pause.fill")
                        .font(.system(size: isRegularLayout ? 14 : 11, weight: .bold))
                        .foregroundColor(TacticalPalette.hudCream)
                        .frame(width: isRegularLayout ? 32 : 26, height: isRegularLayout ? 25 : 20)
                        .background(TacticalPalette.oliveGreen)
                        .cornerRadius(5)
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TacticalPalette.desertSand.opacity(0.55), lineWidth: 1))
                }
                .buttonStyle(.plain)

                Button(action: onMuteToggle) {
                    Image(systemName: hudState.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: isRegularLayout ? 13 : 10, weight: .bold))
                        .foregroundColor(hudState.isMuted ? TacticalPalette.alertOrange : TacticalPalette.hudCream)
                        .frame(width: isRegularLayout ? 32 : 26, height: isRegularLayout ? 25 : 20)
                        .background(TacticalPalette.armorSteel)
                        .cornerRadius(5)
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TacticalPalette.steelBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Boss Dedicated Armor Bar

    private var bossHealthBar: some View {
        let ratio = max(0, min(1, CGFloat(hudState.bossHealth) / CGFloat(max(1, hudState.bossMaxHealth))))
        let enraged = hudState.isBossEnraged
        return HStack(spacing: 8) {
            HStack(spacing: 4) {
                Image(systemName: enraged ? "flame.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(enraged ? TacticalPalette.fireRed : TacticalPalette.alertOrange)
                Text(hudState.bossName)
                    .font(.system(size: isRegularLayout ? 12 : 10, weight: .black, design: .monospaced))
                    .foregroundColor(TacticalPalette.hudCream)
                if enraged {
                    Text("ENRAGED")
                        .font(.system(size: isRegularLayout ? 9.5 : 8, weight: .black, design: .monospaced))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(TacticalPalette.fireRed)
                        .cornerRadius(3)
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.black.opacity(0.78))
                    RoundedRectangle(cornerRadius: 4)
                        .fill(
                            LinearGradient(
                                colors: enraged
                                    ? [Color(red: 1.0, green: 0.14, blue: 0.06), TacticalPalette.fireRed, TacticalPalette.alertOrange]
                                    : [TacticalPalette.fireRed, TacticalPalette.alertOrange, Color.orange],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(2, geo.size.width * ratio))
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(enraged ? TacticalPalette.fireRed : TacticalPalette.alertOrange, lineWidth: enraged ? 1.5 : 1.2)
                )
            }
            .frame(height: 11)

            Text("\(Int(ratio * 100))%")
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .foregroundColor(enraged ? Color(red: 1.0, green: 0.36, blue: 0.18) : TacticalPalette.alertOrange)
                .frame(width: 34, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(enraged ? Color(red: 66 / 255, green: 14 / 255, blue: 10 / 255).opacity(0.96) : Color(red: 42 / 255, green: 16 / 255, blue: 12 / 255).opacity(0.94))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(enraged ? TacticalPalette.fireRed : TacticalPalette.alertOrange.opacity(0.9), lineWidth: enraged ? 1.8 : 1.4)
                )
        )
    }
}

// MARK: - Throttled 15Hz Live Mini Tactical Radar (Isolated From Main HUD Redraws)

struct MiniRadarView: View {
    @ObservedObject var radarState: RadarHUDState
    let size: CGFloat
    var isFrostStage: Bool = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(
                    isFrostStage
                        ? Color(red: 14 / 255, green: 24 / 255, blue: 34 / 255).opacity(0.96)
                        : Color(red: 12 / 255, green: 24 / 255, blue: 16 / 255).opacity(0.96)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(
                            isFrostStage ? Color(red: 92 / 255, green: 204 / 255, blue: 250 / 255).opacity(0.70) : TacticalPalette.desertSand.opacity(0.65),
                            lineWidth: 1.4
                        )
                )

            if isFrostStage {
                // Stage 1-2 Freight Railway & Refinery Haul Road diamond schematic
                Path { path in
                    path.move(to: CGPoint(x: size * 0.06, y: size * 0.72))
                    path.addLine(to: CGPoint(x: size * 0.94, y: size * 0.16))
                    path.move(to: CGPoint(x: size * 0.06, y: size * 0.16))
                    path.addLine(to: CGPoint(x: size * 0.94, y: size * 0.72))
                }
                .stroke(Color.cyan.opacity(0.36), lineWidth: 1.4)
            } else {
                // Stage 1-1 Angled +30° Water Canal indicator across upper-left sector
                Path { path in
                    path.move(to: CGPoint(x: size * 0.04, y: size * 0.60))
                    path.addLine(to: CGPoint(x: size * 0.88, y: size * 0.08))
                }
                .stroke(Color.cyan.opacity(0.32), lineWidth: 3.5)
            }

            // ±30° Urban Crossroads / Refinery Avenue schematic
            Path { path in
                path.move(to: CGPoint(x: size * 0.08, y: size * 0.84))
                path.addLine(to: CGPoint(x: size * 0.92, y: size * 0.24))
                path.move(to: CGPoint(x: size * 0.08, y: size * 0.24))
                path.addLine(to: CGPoint(x: size * 0.92, y: size * 0.84))
            }
            .stroke(isFrostStage ? Color.white.opacity(0.28) : TacticalPalette.medGreen.opacity(0.32), lineWidth: 1.1)

            Circle()
                .strokeBorder((isFrostStage ? Color.cyan : TacticalPalette.medGreen).opacity(0.22), lineWidth: 0.7)
                .padding(size * 0.22)

            ForEach(radarState.blips) { blip in
                blipDot(for: blip)
                    .position(
                        x: 4 + blip.normalizedX * (size - 8),
                        y: 4 + blip.normalizedY * (size - 8)
                    )
            }
        }
        .frame(width: size, height: size)
        .clipped()
    }

    @ViewBuilder
    private func blipDot(for blip: RadarBlip) -> some View {
        switch blip.kind {
        case .player:
            Circle()
                .fill(Color.green)
                .overlay(Circle().stroke(Color.white, lineWidth: 0.7))
                .frame(width: 5.5, height: 5.5)
        case .hq:
            Rectangle()
                .fill(Color.yellow)
                .frame(width: 5, height: 5)
        case .enemy:
            Circle()
                .fill(Color.red)
                .frame(width: 4, height: 4)
        case .boss:
            Circle()
                .fill(TacticalPalette.alertOrange)
                .overlay(Circle().stroke(Color.white, lineWidth: 1))
                .frame(width: 8.5, height: 8.5)
        case .pickup:
            Circle()
                .fill(Color.cyan)
                .frame(width: 3.5, height: 3.5)
        }
    }
}
