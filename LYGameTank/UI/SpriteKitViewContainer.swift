import SwiftUI
import SpriteKit

/// Native SKView bridge with 120Hz ProMotion support and live debug overlay binding.
struct SpriteKitViewContainer: UIViewRepresentable {
    let scene: BattleScene
    let isDebugEnabled: Bool

    func makeUIView(context: Context) -> SKView {
        let skView = SKView()
        skView.ignoresSiblingOrder = true
        skView.preferredFramesPerSecond = 120
        skView.allowsTransparency = false
        skView.backgroundColor = UIColor(red: 24 / 255, green: 28 / 255, blue: 31 / 255, alpha: 1.0)
        skView.showsFPS = isDebugEnabled
        skView.showsNodeCount = isDebugEnabled
        skView.showsPhysics = isDebugEnabled
        skView.presentScene(scene)
        return skView
    }

    func updateUIView(_ uiView: SKView, context: Context) {
        uiView.showsFPS = isDebugEnabled
        uiView.showsNodeCount = isDebugEnabled
        uiView.showsPhysics = isDebugEnabled
    }
}
