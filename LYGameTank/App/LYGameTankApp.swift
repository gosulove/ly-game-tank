import SwiftUI

@main
struct LYGameTankApp: App {
    var body: some Scene {
        WindowGroup {
            GameContainerView()
                .preferredColorScheme(.dark)
        }
    }
}
