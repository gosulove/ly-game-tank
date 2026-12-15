import SwiftUI

/// Compact embedded translucent Top Tactical HUD overlaid in top SafeArea above the full-screen 2.5D battlefield.
/// Includes STAGE 1-1 (5-tap Hidden Debug trigger), SCORE, expandable >100% ARMOR bar, BOMBS,
/// red warning-styled BOSS IN countdown / IRON BEHEMOTH HP bar, Live Mini Radar, and Pause/Mute controls.
struct TacticalHUDView: View {
    @ObservedObject var hudState: GameHUDState
    let isRegularLayout: Bool
    let onStageTap: () -> Void
    let onPauseToggle: () -> Void
    let onMuteToggle: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            HStack(alignment: .center, spacing: isRegularLayout ? 16 : 8) {
                leftTelemetryColumn
                    .frame(maxWidth: .infinity, alignment: .leading)

                centerBossAlertClock
                    .frame(minWidth: isRegularLayout ? 176 : 108)

                rightRadarAndActions
            }
            .padding(.horizontal, isRegularLayout ? 14 : 9)
            .padding(.vertical, isRegularLayout ? 8 : 6)
            .background(
                RoundedRectangle(cornerRadius: 11)
                    .fill(
                        LinearGradient(
                            colors: [
                                TacticalPalette.armorSteel.opacity(0.86),
                                TacticalPalette.steelDeep.opacity(0.90)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11)
                            .strokeBorder(TacticalPalette.steelBorder.opacity(0.78), lineWidth: 1.2)
                    )
                    .shadow(color: .black.opacity(0.45), radius: 8, x: 0, y: 4)
            )

            if hudState.isBossActive {
                bossHealthBar
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: hudState.isBossActive)
    }

    // MARK: - Left Telemetry (STAGE 1-1, SCORE, ARMOR, BOMBS)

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
                            .fill(Color.black.opacity(0.72))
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
                .frame(maxWidth: isRegularLayout ? 150 : 92)

                Text("\(hudState.armor)/\(hudState.maxArmor)")
                    .font(.system(size: isRegularLayout ? 10 : 8.5, weight: .bold, design: .monospaced))
                    .foregroundColor(hudState.armor <= 30 ? TacticalPalette.fireRed : TacticalPalette.hudCream)
                    .fixedSize()
            }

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
            .foregroundColor(Color(red: 1.0, green: 0.38, blue: 0.22))

            Text(hudState.isBossActive ? "ALERT" : hudState.formattedBossCountdown)
                .font(.system(size: isRegularLayout ? 19 : 15, weight: .black, design: .monospaced))
                .foregroundColor(isUrgent || hudState.isBossActive ? Color(red: 1.0, green: 0.28, blue: 0.18) : Color(red: 1.0, green: 0.86, blue: 0.78))
        }
        .padding(.horizontal, isRegularLayout ? 12 : 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(Color(red: 46 / 255, green: 14 / 255, blue: 12 / 255).opacity(0.92))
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
            MiniRadarView(blips: hudState.radarBlips, size: isRegularLayout ? 56 : 44)

            VStack(spacing: 5) {
                Button(action: onPauseToggle) {
                    Image(systemName: hudState.outcome == .paused ? "play.fill" : "pause.fill")
                        .font(.system(size: isRegularLayout ? 14 : 11, weight: .bold))
                        .foregroundColor(TacticalPalette.hudCream)
                        .frame(width: isRegularLayout ? 32 : 26, height: isRegularLayout ? 25 : 20)
                        .background(TacticalPalette.oliveGreen.opacity(0.9))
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
                        .fill(Color.black.opacity(0.78))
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
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(red: 42 / 255, green: 16 / 255, blue: 12 / 255).opacity(0.92))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(TacticalPalette.alertOrange.opacity(0.9), lineWidth: 1.2)
                )
        )
    }
}

// MARK: - Live Mini Tactical Radar (Shows Canal, Urban Crossroads & Live Unit Blips)

struct MiniRadarView: View {
    let blips: [RadarBlip]
    let size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(red: 12 / 255, green: 24 / 255, blue: 16 / 255).opacity(0.95))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(TacticalPalette.oliveGreen, lineWidth: 1.5)
                )

            // Canal water band indicator (normalized y ≈ 0.28 from top)
            Rectangle()
                .fill(Color.cyan.opacity(0.22))
                .frame(height: 3.5)
                .position(x: size * 0.5, y: size * 0.28)

            // Urban crossroads X schematic lines
            Path { path in
                path.move(to: CGPoint(x: size * 0.14, y: size * 0.88))
                path.addLine(to: CGPoint(x: size * 0.86, y: size * 0.22))
                path.move(to: CGPoint(x: size * 0.86, y: size * 0.88))
                path.addLine(to: CGPoint(x: size * 0.14, y: size * 0.22))
            }
            .stroke(TacticalPalette.medGreen.opacity(0.28), lineWidth: 1.0)

            Circle()
                .strokeBorder(TacticalPalette.medGreen.opacity(0.22), lineWidth: 0.7)
                .padding(size * 0.22)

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
                .overlay(Circle().stroke(Color.white, lineWidth: 0.6))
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
