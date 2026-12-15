import SwiftUI

/// Adaptive Universal Game Container for iPhone 16+ (Compact Portrait) and iPad (Regular Portrait/Landscape).
/// Boots directly into STAGE 1-1 Instant Play with zero menu friction.
struct GameContainerView: View {
    @StateObject private var controller = GameSessionController()

    var body: some View {
        GameStageShellView(controller: controller, hudState: controller.hudState)
    }
}

private struct GameStageShellView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let controller: GameSessionController
    @ObservedObject var hudState: GameHUDState

    private var isRegularLayout: Bool {
        horizontalSizeClass == .regular
    }

    var body: some View {
        GeometryReader { geo in
            let isWideIPad = isRegularLayout && geo.size.width > geo.size.height

            ZStack {
                // Armored steel tactical backdrop extending into safe edges
                LinearGradient(
                    colors: [TacticalPalette.steelDeep, TacticalPalette.armorSteel, TacticalPalette.steelDeep],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                if isWideIPad {
                    // iPad Landscape Ergonomic Layout: Maximized central 2.5D battlefield with bottom-corner controls
                    iPadLandscapeLayout
                } else if isRegularLayout {
                    // iPad Portrait Layout: Large scaled battlefield + ergonomic corner console
                    iPadPortraitLayout
                } else {
                    // iPhone 16+ Compact Portrait Layout: Top HUD + Mid 2.5D Battlefield + Bottom Tactile Console
                    iPhoneCompactLayout
                }

                // Mission Accomplished / Failed / Paused Overlay
                MissionOverlayView(
                    hudState: hudState,
                    onResume: { controller.togglePause() },
                    onRestart: { controller.restartMission() }
                )
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            if hudState.outcome == .playing {
                controller.setPaused(true)
            }
        }
    }

    // MARK: - iPhone 16+ Compact Portrait Layout

    private var iPhoneCompactLayout: some View {
        VStack(spacing: 8) {
            TacticalHUDView(
                hudState: hudState,
                isRegularLayout: false,
                onStageTap: { controller.registerDebugTap() },
                onPauseToggle: { controller.togglePause() },
                onMuteToggle: { controller.toggleMute() }
            )
            .padding(.horizontal, 8)
            .padding(.top, 4)

            battlefieldViewport
                .padding(.horizontal, 6)

            // Bottom physical-feel tactical control deck
            HStack(alignment: .center) {
                TacticalDPadView(diameter: 148) { dir in
                    controller.setMoveDirection(dir)
                }

                Spacer(minLength: 12)

                TacticalActionCluster(
                    bombsCount: hudState.bombs,
                    isRegularLayout: false,
                    onFireChanged: { held in controller.setFireHeld(held) },
                    onBombTap: { controller.triggerBomb() }
                )
            }
            .padding(.horizontal, 18)
            .padding(.top, 4)
            .padding(.bottom, 8)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(TacticalPalette.steelDeep.opacity(0.82))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(TacticalPalette.steelBorder.opacity(0.55), lineWidth: 1)
                    )
                    .padding(.horizontal, 6)
            )
        }
    }

    // MARK: - iPad Portrait Layout

    private var iPadPortraitLayout: some View {
        VStack(spacing: 12) {
            TacticalHUDView(
                hudState: hudState,
                isRegularLayout: true,
                onStageTap: { controller.registerDebugTap() },
                onPauseToggle: { controller.togglePause() },
                onMuteToggle: { controller.toggleMute() }
            )
            .padding(.horizontal, 20)
            .padding(.top, 8)

            ZStack(alignment: .bottom) {
                battlefieldViewport
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)

                HStack(alignment: .bottom) {
                    TacticalDPadView(diameter: 176) { dir in
                        controller.setMoveDirection(dir)
                    }
                    Spacer()
                    TacticalActionCluster(
                        bombsCount: hudState.bombs,
                        isRegularLayout: true,
                        onFireChanged: { held in controller.setFireHeld(held) },
                        onBombTap: { controller.triggerBomb() }
                    )
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 18)
            }
        }
    }

    // MARK: - iPad Landscape Layout

    private var iPadLandscapeLayout: some View {
        VStack(spacing: 10) {
            TacticalHUDView(
                hudState: hudState,
                isRegularLayout: true,
                onStageTap: { controller.registerDebugTap() },
                onPauseToggle: { controller.togglePause() },
                onMuteToggle: { controller.toggleMute() }
            )
            .padding(.horizontal, 24)
            .padding(.top, 8)

            HStack(alignment: .bottom, spacing: 18) {
                VStack {
                    Spacer()
                    TacticalDPadView(diameter: 180) { dir in
                        controller.setMoveDirection(dir)
                    }
                }
                .padding(.leading, 20)
                .padding(.bottom, 20)

                battlefieldViewport
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                VStack {
                    Spacer()
                    TacticalActionCluster(
                        bombsCount: hudState.bombs,
                        isRegularLayout: true,
                        onFireChanged: { held in controller.setFireHeld(held) },
                        onBombTap: { controller.triggerBomb() }
                    )
                }
                .padding(.trailing, 20)
                .padding(.bottom, 24)
            }
            .padding(.bottom, 8)
        }
    }

    // MARK: - Framed 2.5D Battlefield Viewport

    private var battlefieldViewport: some View {
        ZStack {
            SpriteKitViewContainer(
                scene: controller.scene,
                isDebugEnabled: hudState.isDebugEnabled
            )
            .aspectRatio(13.0 / 15.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(TacticalPalette.steelBorder, lineWidth: 2)
            )
            .shadow(color: .black.opacity(0.65), radius: 10, x: 0, y: 4)

            if hudState.isBossWarningActive {
                BossWarningBannerView(bossName: hudState.bossName)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.2), value: hudState.isBossWarningActive)
    }
}

// MARK: - Session Controller Bridging SwiftUI & SpriteKit

@MainActor
final class GameSessionController: ObservableObject {
    let hudState: GameHUDState
    let scene: BattleScene

    private var debugTapCount: Int = 0
    private var lastDebugTapTime: Date = .distantPast

    init() {
        let stage = MapLoader.shared.loadStage(named: "stage_1_1")
        let hud = GameHUDState()
        hud.reset(from: stage)
        self.hudState = hud
        self.scene = BattleScene(stage: stage, hudState: hud)
        HapticManager.shared.prepare()
    }

    func setMoveDirection(_ direction: Direction?) {
        scene.setMoveDirection(direction)
    }

    func setFireHeld(_ held: Bool) {
        scene.setFireHeld(held)
    }

    func triggerBomb() {
        scene.triggerTacticalBomb()
    }

    func togglePause() {
        if hudState.outcome == .paused {
            setPaused(false)
        } else if hudState.outcome == .playing {
            setPaused(true)
        }
    }

    func setPaused(_ paused: Bool) {
        scene.setPaused(paused)
    }

    func toggleMute() {
        hudState.isMuted.toggle()
        SoundEngine.shared.isMuted = hudState.isMuted
    }

    func restartMission() {
        scene.restartMission()
    }

    /// Hidden Debug Toggle: 5 rapid taps on STAGE 1-1 within 2 seconds toggles physics wireframes & FPS.
    func registerDebugTap() {
        let now = Date()
        if now.timeIntervalSince(lastDebugTapTime) > 2.0 {
            debugTapCount = 0
        }
        lastDebugTapTime = now
        debugTapCount += 1
        if debugTapCount >= 5 {
            debugTapCount = 0
            hudState.isDebugEnabled.toggle()
            scene.setDebugOverlay(enabled: hudState.isDebugEnabled)
            HapticManager.shared.hit()
        }
    }
}
