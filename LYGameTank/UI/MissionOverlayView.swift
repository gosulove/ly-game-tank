import SwiftUI

// MARK: - Boss Incoming Alert Banner

struct BossWarningBannerView: View {
    let bossName: String
    var isFrostStage: Bool = false
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text("WARNING: BOSS INCOMING")
                    .font(.system(size: 17, weight: .black, design: .monospaced))
                    .tracking(1.4)
                Image(systemName: "exclamationmark.triangle.fill")
            }
            .foregroundColor(.white)

            Text(isFrostStage ? "\(bossName) BREACHING REFINERY DEFENSES" : "\(bossName) BREACHING CENTRAL BRIDGE")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundColor(Color(red: 1.0, green: 0.86, blue: 0.45))
                .tracking(1.2)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 168 / 255, green: 22 / 255, blue: 10 / 255).opacity(pulse ? 0.94 : 0.72),
                    TacticalPalette.alertOrange.opacity(pulse ? 0.94 : 0.72),
                    Color(red: 168 / 255, green: 22 / 255, blue: 10 / 255).opacity(pulse ? 0.94 : 0.72)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .overlay(Rectangle().frame(height: 2.5).foregroundColor(Color.yellow), alignment: .top)
        .overlay(Rectangle().frame(height: 2.5).foregroundColor(Color.yellow), alignment: .bottom)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.35).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

// MARK: - Compact Riveted Stage Selector (STAGE 1-1 / STAGE 1-2)

struct RivetedStageSelectorBar: View {
    let selectedStageFile: String
    let onSelect: (String) -> Void

    var body: some View {
        HStack(spacing: 8) {
            stageButton(
                file: "stage_1_1",
                code: "STAGE 1-1",
                zone: "CROSSING",
                accent: TacticalPalette.desertSand
            )
            stageButton(
                file: "stage_1_2",
                code: "STAGE 1-2",
                zone: "REFINERY",
                accent: Color(red: 92 / 255, green: 204 / 255, blue: 250 / 255)
            )
        }
        .padding(5)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(Color.black.opacity(0.55))
                .overlay(
                    RoundedRectangle(cornerRadius: 9)
                        .strokeBorder(TacticalPalette.steelBorder.opacity(0.85), lineWidth: 1.2)
                )
        )
    }

    private func stageButton(file: String, code: String, zone: String, accent: Color) -> some View {
        let active = (selectedStageFile == file)
        return Button {
            onSelect(file)
        } label: {
            VStack(spacing: 2) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(active ? accent : Color.gray.opacity(0.45))
                        .frame(width: 5.5, height: 5.5)
                    Text(code)
                        .font(.system(size: 11.5, weight: .black, design: .monospaced))
                        .lineLimit(1)
                }
                Text(zone)
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .tracking(0.6)
                    .opacity(active ? 0.95 : 0.62)
                    .lineLimit(1)
            }
            .foregroundColor(active ? .white : TacticalPalette.hudCream.opacity(0.72))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(
                        active
                            ? LinearGradient(
                                colors: [TacticalPalette.oliveGreen, TacticalPalette.armorSteel],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            : LinearGradient(
                                colors: [TacticalPalette.steelDeep.opacity(0.9), TacticalPalette.armorSteel.opacity(0.6)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(active ? accent : TacticalPalette.steelBorder.opacity(0.45), lineWidth: active ? 1.6 : 1.0)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Tactical Launch Briefing Overlay (Start Button + Compact Riveted Stage Selector Underneath)

struct MissionBriefingOverlayView: View {
    @ObservedObject var hudState: GameHUDState
    let onStartMission: () -> Void
    let onSelectStage: (String) -> Void

    var body: some View {
        if hudState.isShowingBriefing {
            ZStack {
                Color.black.opacity(0.42)
                    .ignoresSafeArea()

                VStack(spacing: 14) {
                    VStack(spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: hudState.isFrostStage ? "snowflake" : "scope")
                                .font(.system(size: 13, weight: .black))
                                .foregroundColor(hudState.isFrostStage ? Color(red: 92 / 255, green: 204 / 255, blue: 250 / 255) : TacticalPalette.alertOrange)
                            Text("TACTICAL DEPLOYMENT")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .tracking(1.6)
                                .foregroundColor(TacticalPalette.desertSand)
                        }

                        Text("\(hudState.stageName): \(hudState.stageSubtitle)")
                            .font(.system(size: 16.5, weight: .black, design: .monospaced))
                            .foregroundColor(TacticalPalette.hudCream)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.82)

                        Text("BOSS TARGET: \(hudState.bossName)  •  T-\(hudState.formattedBossCountdown)")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(TacticalPalette.alertOrange)
                            .tracking(0.6)
                    }

                    // Primary Start Button
                    Button(action: onStartMission) {
                        HStack(spacing: 8) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 14, weight: .black))
                            Text("START MISSION")
                                .font(.system(size: 15.5, weight: .black, design: .monospaced))
                                .tracking(1.4)
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            LinearGradient(
                                colors: [TacticalPalette.medGreen, Color(red: 28 / 255, green: 126 / 255, blue: 56 / 255)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .cornerRadius(9)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9)
                                .strokeBorder(Color.white.opacity(0.50), lineWidth: 1.4)
                        )
                        .shadow(color: TacticalPalette.medGreen.opacity(0.45), radius: 8, x: 0, y: 3)
                    }
                    .buttonStyle(.plain)

                    // Compact Riveted Stage Selector directly underneath Start Mission button
                    VStack(spacing: 5) {
                        Text("SELECT OPERATION SECTOR")
                            .font(.system(size: 9, weight: .black, design: .monospaced))
                            .tracking(1.2)
                            .foregroundColor(TacticalPalette.desertSand.opacity(0.9))

                        RivetedStageSelectorBar(
                            selectedStageFile: hudState.selectedStageFile,
                            onSelect: onSelectStage
                        )
                    }
                }
                .padding(20)
                .frame(maxWidth: 344)
                .background(RivetedArmorBackground(cornerRadius: 16))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(
                            hudState.isFrostStage
                                ? Color(red: 92 / 255, green: 204 / 255, blue: 250 / 255).opacity(0.85)
                                : TacticalPalette.desertSand.opacity(0.85),
                            lineWidth: 2
                        )
                )
                .shadow(color: .black.opacity(0.75), radius: 22, x: 0, y: 10)
                .padding(.horizontal, 24)
            }
        }
    }
}

// MARK: - Victory (Green Military Medal) / Defeat / Pause Overlays

struct MissionOverlayView: View {
    @ObservedObject var hudState: GameHUDState
    let onResume: () -> Void
    let onRestart: () -> Void
    let onSelectStage: (String) -> Void

    var body: some View {
        switch hudState.outcome {
        case .playing:
            EmptyView()
        case .paused:
            modalCard(
                badgeIcon: "pause.circle.fill",
                badgeColor: TacticalPalette.desertSand,
                title: "MISSION PAUSED",
                subtitle: "\(hudState.stageName): \(hudState.stageSubtitle)",
                accentColor: TacticalPalette.desertSand,
                primaryTitle: "RESUME",
                primaryAction: onResume,
                secondaryTitle: "RESTART",
                secondaryAction: onRestart,
                showStageSelector: true
            )
        case .victory:
            let hasNextStage = (hudState.stageId == "1-1")
            modalCard(
                badgeIcon: "medal.fill",
                badgeColor: Color(red: 244 / 255, green: 204 / 255, blue: 72 / 255),
                title: "MISSION ACCOMPLISHED",
                subtitle: "\(hudState.bossName) NEUTRALIZED",
                accentColor: TacticalPalette.medGreen,
                primaryTitle: hasNextStage ? "NEXT STAGE -> 1-2" : "PLAY AGAIN",
                primaryAction: hasNextStage ? { onSelectStage("stage_1_2") } : onRestart,
                secondaryTitle: hasNextStage ? "PLAY AGAIN" : "STAGE 1-1",
                secondaryAction: hasNextStage ? onRestart : { onSelectStage("stage_1_1") },
                showStageSelector: false
            )
        case .defeat(let reason):
            modalCard(
                badgeIcon: "xmark.shield.fill",
                badgeColor: TacticalPalette.fireRed,
                title: "MISSION FAILED",
                subtitle: reason,
                accentColor: TacticalPalette.fireRed,
                primaryTitle: "RETRY",
                primaryAction: onRestart,
                secondaryTitle: nil,
                secondaryAction: nil,
                showStageSelector: true
            )
        }
    }

    private func modalCard(
        badgeIcon: String,
        badgeColor: Color,
        title: String,
        subtitle: String,
        accentColor: Color,
        primaryTitle: String,
        primaryAction: @escaping () -> Void,
        secondaryTitle: String?,
        secondaryAction: (() -> Void)?,
        showStageSelector: Bool
    ) -> some View {
        let hqPct = Int((Double(hudState.hqHealth) / Double(max(1, hudState.hqMaxHealth))) * 100.0)

        return ZStack {
            Color.black.opacity(0.74)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(accentColor.opacity(0.22))
                        .frame(width: 64, height: 64)
                        .overlay(Circle().strokeBorder(accentColor, lineWidth: 2.2))
                    Image(systemName: badgeIcon)
                        .font(.system(size: 30, weight: .black))
                        .foregroundColor(badgeColor)
                }

                VStack(spacing: 4) {
                    Text(title)
                        .font(.system(size: 20, weight: .black, design: .monospaced))
                        .foregroundColor(accentColor)
                        .multilineTextAlignment(.center)
                        .tracking(1.1)

                    Text(subtitle)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(TacticalPalette.hudCream.opacity(0.92))
                        .multilineTextAlignment(.center)
                        .tracking(0.9)
                }

                VStack(spacing: 7) {
                    statRow(label: "FINAL SCORE", value: hudState.formattedScore)
                    statRow(label: "HOSTILES DESTROYED", value: "\(hudState.enemiesDestroyed)")
                    statRow(label: "WEAPON TIER", value: "WPN LV.\(hudState.weaponLevel)")
                    statRow(label: "HQ INTEGRITY", value: "\(hqPct)%")
                    statRow(label: "MISSION TIME", value: hudState.formattedElapsedTime)
                }
                .padding(12)
                .background(Color.black.opacity(0.48))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(accentColor.opacity(0.45), lineWidth: 1)
                )

                VStack(spacing: 9) {
                    Button(action: primaryAction) {
                        Text(primaryTitle)
                            .font(.system(size: 15, weight: .black, design: .monospaced))
                            .tracking(1.2)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(
                                LinearGradient(
                                    colors: [accentColor, accentColor.opacity(0.76)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .strokeBorder(Color.white.opacity(0.45), lineWidth: 1.2)
                            )
                    }
                    .buttonStyle(.plain)

                    if let secondaryTitle, let secondaryAction {
                        Button(action: secondaryAction) {
                            Text(secondaryTitle)
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .tracking(1.0)
                                .foregroundColor(TacticalPalette.hudCream)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(TacticalPalette.armorSteel)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .strokeBorder(TacticalPalette.steelBorder, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }

                    if showStageSelector {
                        RivetedStageSelectorBar(
                            selectedStageFile: hudState.selectedStageFile,
                            onSelect: onSelectStage
                        )
                        .padding(.top, 2)
                    }
                }
            }
            .padding(22)
            .frame(maxWidth: 354)
            .background(RivetedArmorBackground(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(accentColor.opacity(0.88), lineWidth: 2)
            )
            .shadow(color: .black.opacity(0.78), radius: 24, x: 0, y: 12)
            .padding(.horizontal, 24)
        }
    }

    private func statRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundColor(TacticalPalette.desertSand)
            Spacer()
            Text(value)
                .font(.system(size: 13.5, weight: .black, design: .monospaced))
                .foregroundColor(TacticalPalette.hudCream)
        }
    }
}
