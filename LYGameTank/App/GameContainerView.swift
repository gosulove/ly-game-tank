import SwiftUI

/// Full-Screen Edge-to-Edge 2.5D Isometric Battlefield Container (iPhone 16+ & iPad).
/// Eliminates black letterboxing: the live SpriteKit battlefield fills 100% of the screen,
/// with compact embedded Tactical HUD & 360° Military Controls positioned inside SafeArea.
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
        ZStack {
            // 1. Edge-to-Edge Full-Screen 2.5D Isometric Battlefield (Zero Black Bars!)
            SpriteKitViewContainer(
                scene: controller.scene,
                isDebugEnabled: hudState.isDebugEnabled
            )
            .ignoresSafeArea()

            // 2. Compact SafeArea-Aware HUD & Floating Military Control Pods
            VStack(spacing: 0) {
                TacticalHUDView(
                    hudState: hudState,
                    isRegularLayout: isRegularLayout,
                    onStageTap: { controller.registerDebugTap() },
                    onPauseToggle: { controller.togglePause() },
                    onMuteToggle: { controller.toggleMute() }
                )
                .padding(.horizontal, isRegularLayout ? 20 : 10)
                .padding(.top, isRegularLayout ? 8 : 4)

                Spacer()

                if hudState.isBossWarningActive {
                    BossWarningBannerView(bossName: hudState.bossName, isFrostStage: hudState.isFrostStage)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }

                Spacer()

                // Bottom Ergonomic Riveted Military Control Pods (Floating over full-screen battlefield)
                HStack(alignment: .bottom, spacing: 8) {
                    TacticalAnalogJoystickView(diameter: isRegularLayout ? 162 : 128) { vector in
                        controller.setJoystickVector(vector)
                    }

                    Spacer(minLength: 8)

                    TacticalActionCluster(
                        bombsCount: hudState.bombs,
                        isRegularLayout: isRegularLayout,
                        onFireChanged: { held in controller.setFireHeld(held) },
                        onBombTap: { controller.triggerBomb() }
                    )
                }
                .padding(.horizontal, isRegularLayout ? 24 : 10)
                .padding(.bottom, isRegularLayout ? 16 : 8)
            }
            .animation(.easeInOut(duration: 0.2), value: hudState.isBossWarningActive)

            // 3. Tactical Launch Overlay (Start Mission + Compact Riveted Stage 1-1 / 1-2 Selector)
            MissionBriefingOverlayView(
                hudState: hudState,
                onStartMission: { controller.startMission() },
                onSelectStage: { file in controller.selectStage(named: file, autoStart: false) }
            )

            // 4. Victory (with NEXT STAGE -> 1-2) / Defeat / Pause Overlays
            MissionOverlayView(
                hudState: hudState,
                onResume: { controller.togglePause() },
                onRestart: { controller.restartMission() },
                onSelectStage: { file in controller.selectStage(named: file, autoStart: true) }
            )
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            if hudState.outcome == .playing && !hudState.isShowingBriefing {
                controller.setPaused(true)
            }
        }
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
        hud.isShowingBriefing = true
        self.hudState = hud
        self.scene = BattleScene(stage: stage, stageFileName: "stage_1_1", hudState: hud)
        HapticManager.shared.prepare()
    }

    func startMission() {
        scene.beginMissionFromBriefing()
    }

    func selectStage(named fileName: String, autoStart: Bool) {
        scene.loadStage(named: fileName, autoStart: autoStart)
    }

    func setJoystickVector(_ vector: CGVector) {
        scene.setJoystickVector(vector)
    }

    func setFireHeld(_ held: Bool) {
        scene.setFireHeld(held)
    }

    func triggerBomb() {
        scene.triggerTacticalBomb()
    }

    func togglePause() {
        guard !hudState.isShowingBriefing else { return }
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
