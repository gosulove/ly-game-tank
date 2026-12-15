import SwiftUI

/// Top Tactical Military HUD featuring Stage label (5-tap Hidden Debug trigger), Score,
/// Expandable Armor bar (>100% cap), Bomb icons, Boss Countdown / Boss HP bar,
/// Live Mini Tactical Radar, and Pause/Mute buttons.
struct TacticalHUDView: View {
    @ObservedObject var hudState: GameHUDState
    let isRegularLayout: Bool
    let onStageTap: () -> Void
    let onPauseToggle: () -> Void
    let onMuteToggle: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            HStack(alignment: .center, spacing: isRegularLayout ? 16 : 8) {
                // LEFT: Stage, Score, Armor Bar, Bomb Icons
                leftTelemetryColumn
                    .frame(maxWidth: .infinity, alignment: .leading)

                // CENTER: Boss Countdown OR Active Boss Health Status
                centerMissionClock
                    .frame(minWidth: isRegularLayout ? 175 : 108)

                // RIGHT: Mini Tactical Radar + Pause / Mute Quick Buttons
                rightRadarAndActions
            }
            .padding(.horizontal, isRegularLayout ? 16 : 10)
            .padding(.vertical, isRegularLayout ? 8 : 6)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(
                        LinearGradient(
                            colors: [TacticalPalette.armorSteel, TacticalPalette.steelDeep],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(TacticalPalette.steelBorder.opacity(0.8), lineWidth: 1.2)
                    )
            )

            // Expanded Boss Armor Bar when IRON BEHEMOTH enters the arena
            if hudState.isBossActive {
                bossHealthBar
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: hudState.isBossActive)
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

            // Expandable Armor Bar (Supports exceeding initial 100% max)
            HStack(spacing: 5) {
                Text("ARMOR")
                    .font(.system(size: isRegularLayout ? 10 : 8.5, weight: .heavy, design: .monospaced))
                    .foregroundColor(TacticalPalette.desertSand)

                GeometryReader { geo in
                    let pct = max(0, min(1, CGFloat(hudState.armor) / CGFloat(max(1, hudState.maxArmor))))
                    let isOvercharged = hudState.maxArmor > hudState.baseArmor
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.black.opacity(0.65))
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
                .frame(maxWidth: isRegularLayout ? 150 : 96)

                Text("\(hudState.armor)/\(hudState.maxArmor)")
                    .font(.system(size: isRegularLayout ? 10 : 8.5, weight: .bold, design: .monospaced))
                    .foregroundColor(hudState.armor <= 30 ? TacticalPalette.alertOrange : TacticalPalette.hudCream)
                    .fixedSize()
            }

            // Bomb Stock Indicators
            HStack(spacing: 4) {
                Text("BOMBS")
                    .font(.system(size: isRegularLayout ? 10 : 8.5, weight: .heavy, design: .monospaced))
                    .foregroundColor(TacticalPalette.desertSand)
                HStack(spacing: 3) {
                    ForEach(0..<hudState.maxBombs, id: \.self) { idx in
                        Image(systemName: idx < hudState.bombs ? "flame.fill" : "flame")
                            .font(.system(size: isRegularLayout ? 11 : 9, weight: .bold))
                            .foregroundColor(idx < hudState.bombs ? TacticalPalette.alertOrange : Color.gray.opacity(0.35))
                    }
                }
            }
        }
    }

    private func armorBarColors(ratio: CGFloat, overcharged: Bool) -> [Color] {
        if ratio <= 0.30 {
            return [TacticalPalette.fireRed, TacticalPalette.alertOrange]
        }
        if overcharged {
            return [TacticalPalette.medGreen, Color(red: 0.42, green: 0.94, blue: 0.62)]
        }
        return [TacticalPalette.oliveGreen, TacticalPalette.medGreen]
    }

    // MARK: - Center Boss Countdown

    private var centerMissionClock: some View {
        let isUrgent = !hudState.isBossActive && hudState.bossCountdown <= 10.0
        return VStack(spacing: 2) {
            Text(hudState.isBossActive ? "BOSS ENGAGED" : "BOSS IN")
                .font(.system(size: isRegularLayout ? 10 : 8.5, weight: .black, design: .monospaced))
                .foregroundColor(hudState.isBossActive || isUrgent ? TacticalPalette.alertOrange : TacticalPalette.desertSand)
                .tracking(0.8)

            Text(hudState.isBossActive ? "ALERT" : hudState.formattedBossCountdown)
                .font(.system(size: isRegularLayout ? 20 : 15, weight: .black, design: .monospaced))
                .foregroundColor(hudState.isBossActive || isUrgent ? Color(red: 1.0, green: 0.42, blue: 0.14) : TacticalPalette.hudCream)
        }
        .padding(.horizontal, isRegularLayout ? 12 : 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(Color.black.opacity(0.5))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(
                            (hudState.isBossActive || isUrgent) ? TacticalPalette.alertOrange : TacticalPalette.steelBorder.opacity(0.7),
                            lineWidth: 1.2
                        )
                )
        )
    }

    // MARK: - Right Mini Tactical Radar & Controls

    private var rightRadarAndActions: some View {
        HStack(spacing: isRegularLayout ? 10 : 6) {
            MiniRadarView(blips: hudState.radarBlips, size: isRegularLayout ? 56 : 44)

            VStack(spacing: 5) {
                Button(action: onPauseToggle) {
                    Image(systemName: hudState.outcome == .paused ? "play.fill" : "pause.fill")
                        .font(.system(size: isRegularLayout ? 14 : 11, weight: .bold))
                        .foregroundColor(TacticalPalette.hudCream)
                        .frame(width: isRegularLayout ? 32 : 26, height: isRegularLayout ? 25 : 20)
                        .background(TacticalPalette.oliveGreen.opacity(0.85))
                        .cornerRadius(5)
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TacticalPalette.steelBorder, lineWidth: 1))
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
        return HStack(spacing: 8) {
            HStack(spacing: 4) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(TacticalPalette.alertOrange)
                Text(hudState.bossName)
                    .font(.system(size: isRegularLayout ? 12 : 10, weight: .black, design: .monospaced))
                    .foregroundColor(TacticalPalette.hudCream)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.black.opacity(0.75))
                    RoundedRectangle(cornerRadius: 4)
                        .fill(
                            LinearGradient(
                                colors: [TacticalPalette.fireRed, TacticalPalette.alertOrange, Color.orange],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(2, geo.size.width * ratio))
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(TacticalPalette.alertOrange, lineWidth: 1.2)
                )
            }
            .frame(height: 11)

            Text("\(Int(ratio * 100))%")
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .foregroundColor(TacticalPalette.alertOrange)
                .frame(width: 34, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(Color(red: 36 / 255, green: 18 / 255, blue: 14 / 255).opacity(0.95))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(TacticalPalette.alertOrange.opacity(0.85), lineWidth: 1.2)
                )
        )
    }
}

// MARK: - Live Mini Tactical Radar

struct MiniRadarView: View {
    let blips: [RadarBlip]
    let size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(red: 14 / 255, green: 26 / 255, blue: 18 / 255))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(TacticalPalette.oliveGreen, lineWidth: 1.5)
                )

            // Radar crosshairs & concentric sweep ring
            Path { path in
                path.move(to: CGPoint(x: size * 0.5, y: 2))
                path.addLine(to: CGPoint(x: size * 0.5, y: size - 2))
                path.move(to: CGPoint(x: 2, y: size * 0.5))
                path.addLine(to: CGPoint(x: size - 2, y: size * 0.5))
            }
            .stroke(TacticalPalette.medGreen.opacity(0.25), lineWidth: 0.7)

            Circle()
                .strokeBorder(TacticalPalette.medGreen.opacity(0.25), lineWidth: 0.7)
                .padding(size * 0.22)

            // Live battlefield blips
            ForEach(blips) { blip in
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
                .frame(width: 5, height: 5)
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
                .frame(width: 8, height: 8)
        case .pickup:
            Circle()
                .fill(Color.cyan)
                .frame(width: 3.5, height: 3.5)
        }
    }
}
