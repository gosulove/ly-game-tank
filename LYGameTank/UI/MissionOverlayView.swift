import SwiftUI

// MARK: - Boss Incoming Alert Banner

struct BossWarningBannerView: View {
    let bossName: String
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

            Text("\(bossName) BREACHING CENTRAL BRIDGE")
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

// MARK: - Victory (Green Military Medal) / Defeat / Pause Overlays

struct MissionOverlayView: View {
    @ObservedObject var hudState: GameHUDState
    let onResume: () -> Void
    let onRestart: () -> Void

    var body: some View {
        switch hudState.outcome {
        case .playing:
            EmptyView()
        case .paused:
            modalCard(
                badgeIcon: "pause.circle.fill",
                badgeColor: TacticalPalette.desertSand,
                title: "MISSION PAUSED",
                subtitle: "TACTICAL OPERATIONS ON STANDBY",
                accentColor: TacticalPalette.desertSand,
                primaryTitle: "RESUME",
                primaryAction: onResume,
                secondaryTitle: "RESTART",
                secondaryAction: onRestart
            )
        case .victory:
            modalCard(
                badgeIcon: "medal.fill",
                badgeColor: Color(red: 244 / 255, green: 204 / 255, blue: 72 / 255),
                title: "MISSION ACCOMPLISHED",
                subtitle: "IRON BEHEMOTH NEUTRALIZED",
                accentColor: TacticalPalette.medGreen,
                primaryTitle: "PLAY AGAIN",
                primaryAction: onRestart,
                secondaryTitle: nil,
                secondaryAction: nil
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
                secondaryAction: nil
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
        secondaryAction: (() -> Void)?
    ) -> some View {
        let hqPct = Int((Double(hudState.hqHealth) / Double(max(1, hudState.hqMaxHealth))) * 100.0)

        return ZStack {
            Color.black.opacity(0.74)
                .ignoresSafeArea()

            VStack(spacing: 15) {
                // Military Honor Medal / Status Emblem
                ZStack {
                    Circle()
                        .fill(accentColor.opacity(0.22))
                        .frame(width: 68, height: 68)
                        .overlay(Circle().strokeBorder(accentColor, lineWidth: 2.2))
                    Image(systemName: badgeIcon)
                        .font(.system(size: 32, weight: .black))
                        .foregroundColor(badgeColor)
                }

                VStack(spacing: 5) {
                    Text(title)
                        .font(.system(size: 21, weight: .black, design: .monospaced))
                        .foregroundColor(accentColor)
                        .multilineTextAlignment(.center)
                        .tracking(1.1)

                    Text(subtitle)
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .foregroundColor(TacticalPalette.hudCream.opacity(0.92))
                        .tracking(1.0)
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

                VStack(spacing: 10) {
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
                }
            }
            .padding(22)
            .frame(maxWidth: 350)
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
