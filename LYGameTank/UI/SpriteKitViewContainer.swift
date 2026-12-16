import SwiftUI
import SpriteKit

/// Native SKView bridge locked to a rock-steady 60 FPS with GPU batching and culling enabled.
struct SpriteKitViewContainer: UIViewRepresentable {
    let scene: BattleScene
    let isDebugEnabled: Bool

    func makeUIView(context: Context) -> SKView {
        let skView = SKView()
        skView.ignoresSiblingOrder = true
        skView.shouldCullNonVisibleNodes = true
        skView.preferredFramesPerSecond = 60
        skView.allowsTransparency = false
        skView.backgroundColor = UIColor(red: 24 / 255, green: 28 / 255, blue: 31 / 255, alpha: 1.0)
        skView.showsFPS = isDebugEnabled
        skView.showsNodeCount = isDebugEnabled
        skView.showsPhysics = isDebugEnabled
        skView.presentScene(scene)
        return skView
    }

    func updateUIView(_ uiView: SKView, context: Context) {
        if uiView.preferredFramesPerSecond != 60 {
            uiView.preferredFramesPerSecond = 60
        }
        uiView.ignoresSiblingOrder = true
        uiView.shouldCullNonVisibleNodes = true
        uiView.showsFPS = isDebugEnabled
        uiView.showsNodeCount = isDebugEnabled
        uiView.showsPhysics = isDebugEnabled
    }
}
