import UIKit

/// Centralized tactile haptic engine for weapon recoil, damage, bomb shockwaves, and Boss destruction.
@MainActor
final class HapticManager {
    static let shared = HapticManager()

    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let heavyImpact = UIImpactFeedbackGenerator(style: .heavy)
    private let rigidImpact = UIImpactFeedbackGenerator(style: .rigid)
    private let notification = UINotificationFeedbackGenerator()

    private init() {
        prepare()
    }

    func prepare() {
        lightImpact.prepare()
        mediumImpact.prepare()
        heavyImpact.prepare()
        rigidImpact.prepare()
        notification.prepare()
    }

    func fire() {
        lightImpact.impactOccurred(intensity: 0.65)
    }

    func hit() {
        mediumImpact.impactOccurred(intensity: 0.8)
    }

    func pickup() {
        notification.notificationOccurred(.success)
    }

    func bombBlast() {
        heavyImpact.impactOccurred(intensity: 1.0)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) { [weak self] in
            self?.rigidImpact.impactOccurred(intensity: 0.95)
        }
    }

    func bossWarning() {
        notification.notificationOccurred(.warning)
    }

    func bossExplosion() {
        heavyImpact.impactOccurred(intensity: 1.0)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in
            self?.heavyImpact.impactOccurred(intensity: 0.9)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.34) { [weak self] in
            self?.notification.notificationOccurred(.success)
        }
    }

    func defeat() {
        notification.notificationOccurred(.error)
    }
}
