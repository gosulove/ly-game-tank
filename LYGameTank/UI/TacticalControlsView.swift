import SwiftUI
import UIKit

// MARK: - 360° Multi-Touch Tactical Analog Joystick (with Outer 4-Way Cardinal Ticks)

struct TacticalAnalogJoystickView: View {
    let diameter: CGFloat
    let onVectorChange: (CGVector) -> Void

    @State private var normalizedVector: CGVector = .zero

    private var maxThumbOffset: CGFloat {
        diameter * 0.31
    }

    var body: some View {
        let isActive = hypot(normalizedVector.dx, normalizedVector.dy) > 0.08

        ZStack {
            // Outer armored steel translucent housing
            Circle()
                .fill(
                    RadialGradient(
                        colors: [TacticalPalette.armorSteel.opacity(0.76), TacticalPalette.steelDeep.opacity(0.88)],
                        center: .center,
                        startRadius: 8,
                        endRadius: diameter * 0.55
                    )
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            isActive ? TacticalPalette.alertOrange.opacity(0.9) : TacticalPalette.steelBorder.opacity(0.85),
                            lineWidth: 2.2
                        )
                )
                .shadow(color: .black.opacity(0.55), radius: 10, x: 0, y: 4)

            // Inner degree guide rings
            Circle()
                .strokeBorder(TacticalPalette.desertSand.opacity(0.24), lineWidth: 1.0)
                .padding(diameter * 0.16)

            Circle()
                .strokeBorder(TacticalPalette.desertSand.opacity(0.16), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .padding(diameter * 0.30)

            // Outer 4-way cardinal compass ticks (N / S / W / E visual reference)
            cardinalTick(icon: "chevron.up", dx: 0, dy: -diameter * 0.40, active: normalizedVector.dy > 0.35)
            cardinalTick(icon: "chevron.down", dx: 0, dy: diameter * 0.40, active: normalizedVector.dy < -0.35)
            cardinalTick(icon: "chevron.left", dx: -diameter * 0.40, dy: 0, active: normalizedVector.dx < -0.35)
            cardinalTick(icon: "chevron.right", dx: diameter * 0.40, dy: 0, active: normalizedVector.dx > 0.35)

            // 3D Machined Analog Thumb Puck (UIKit Y is inverted relative to SpriteKit +Y)
            Circle()
                .fill(
                    RadialGradient(
                        colors: isActive
                            ? [TacticalPalette.alertOrange, TacticalPalette.rustBrick]
                            : [Color(red: 82 / 255, green: 92 / 255, blue: 98 / 255), TacticalPalette.armorSteel],
                        center: .topLeading,
                        startRadius: 4,
                        endRadius: diameter * 0.24
                    )
                )
                .frame(width: diameter * 0.40, height: diameter * 0.40)
                .overlay(
                    Circle()
                        .strokeBorder(isActive ? TacticalPalette.hudCream : TacticalPalette.desertSand.opacity(0.75), lineWidth: 2)
                )
                .overlay(
                    Circle()
                        .strokeBorder(Color.black.opacity(0.35), lineWidth: 3)
                        .padding(6)
                )
                .shadow(color: .black.opacity(0.65), radius: 6, x: 0, y: 4)
                .offset(
                    x: normalizedVector.dx * maxThumbOffset,
                    y: -normalizedVector.dy * maxThumbOffset
                )

            // Native UIKit multi-touch analog tracker
            AnalogStickTouchCatcher(maxRadius: maxThumbOffset) { vec in
                normalizedVector = vec
                onVectorChange(vec)
            }
        }
        .frame(width: diameter, height: diameter)
        .accessibilityLabel("360 Tactical Steering Joystick")
    }

    private func cardinalTick(icon: String, dx: CGFloat, dy: CGFloat, active: Bool) -> some View {
        Image(systemName: icon)
            .font(.system(size: diameter * 0.10, weight: .black))
            .foregroundColor(active ? TacticalPalette.alertOrange : TacticalPalette.desertSand.opacity(0.65))
            .offset(x: dx, y: dy)
    }
}

private struct AnalogStickTouchCatcher: UIViewRepresentable {
    let maxRadius: CGFloat
    let onVectorChange: (CGVector) -> Void

    func makeUIView(context: Context) -> AnalogStickUIView {
        let view = AnalogStickUIView()
        view.maxRadius = maxRadius
        view.onVectorChange = onVectorChange
        return view
    }

    func updateUIView(_ uiView: AnalogStickUIView, context: Context) {
        uiView.maxRadius = maxRadius
        uiView.onVectorChange = onVectorChange
    }
}

private final class AnalogStickUIView: UIView {
    var maxRadius: CGFloat = 46
    var onVectorChange: ((CGVector) -> Void)?
    private var trackedTouch: UITouch?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = true
        isExclusiveTouch = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if trackedTouch == nil, let touch = touches.first {
            trackedTouch = touch
            emitVector(for: touch.location(in: self))
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = trackedTouch, touches.contains(touch) else { return }
        emitVector(for: touch.location(in: self))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = trackedTouch, touches.contains(touch) {
            trackedTouch = nil
            onVectorChange?(.zero)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = trackedTouch, touches.contains(touch) {
            trackedTouch = nil
            onVectorChange?(.zero)
        }
    }

    private func emitVector(for point: CGPoint) {
        let radius = max(12, maxRadius)
        let dx = point.x - bounds.midX
        // Invert Y so upward drag produces positive SpriteKit +Y
        let dy = -(point.y - bounds.midY)
        let dist = hypot(dx, dy)
        if dist < 4.0 {
            onVectorChange?(.zero)
            return
        }
        let clampedMag = min(1.0, dist / radius)
        let nx = (dx / dist) * clampedMag
        let ny = (dy / dist) * clampedMag
        onVectorChange?(CGVector(dx: nx, dy: ny))
    }
}

// MARK: - Multi-Touch Tactile Hold / Trigger Button (FIRE & BOMB)

struct TacticalActionButton: View {
    let title: String
    let subtitle: String?
    let systemIcon: String
    let diameter: CGFloat
    let topColor: Color
    let bottomColor: Color
    let borderColor: Color
    let isEnabled: Bool
    let isHoldMode: Bool
    let onPressChanged: (Bool) -> Void

    @State private var isPressed = false

    var body: some View {
        ZStack {
            Circle()
                .fill(TacticalPalette.steelDeep.opacity(0.88))
                .overlay(Circle().strokeBorder(TacticalPalette.steelBorder.opacity(0.85), lineWidth: 2))
                .shadow(color: .black.opacity(0.65), radius: 9, x: 0, y: 5)

            Circle()
                .fill(
                    LinearGradient(
                        colors: isEnabled
                            ? (isPressed ? [bottomColor, topColor] : [topColor, bottomColor])
                            : [Color(white: 0.28).opacity(0.85), Color(white: 0.16).opacity(0.85)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .padding(5)
                .overlay(
                    Circle()
                        .strokeBorder(
                            isEnabled ? borderColor.opacity(isPressed ? 1.0 : 0.88) : Color.gray.opacity(0.35),
                            lineWidth: 2.2
                        )
                        .padding(5)
                )
                .scaleEffect(isPressed ? 0.93 : 1.0)
                .offset(y: isPressed ? 2 : 0)

            VStack(spacing: 2) {
                Image(systemName: systemIcon)
                    .font(.system(size: diameter * 0.24, weight: .black))
                Text(title)
                    .font(.system(size: diameter * 0.16, weight: .black, design: .monospaced))
                    .tracking(0.8)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: diameter * 0.13, weight: .bold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.92))
                }
            }
            .foregroundColor(isEnabled ? .white : .white.opacity(0.35))
            .offset(y: isPressed ? 2 : 0)

            HoldTouchCatcher(isEnabled: isEnabled) { down in
                isPressed = down
                if isHoldMode {
                    onPressChanged(down)
                } else if down {
                    onPressChanged(true)
                }
            }
        }
        .frame(width: diameter, height: diameter)
    }
}

private struct HoldTouchCatcher: UIViewRepresentable {
    let isEnabled: Bool
    let onStateChange: (Bool) -> Void

    func makeUIView(context: Context) -> HoldTouchUIView {
        let view = HoldTouchUIView()
        view.isButtonEnabled = isEnabled
        view.onStateChange = onStateChange
        return view
    }

    func updateUIView(_ uiView: HoldTouchUIView, context: Context) {
        uiView.isButtonEnabled = isEnabled
        uiView.onStateChange = onStateChange
    }
}

private final class HoldTouchUIView: UIView {
    var isButtonEnabled: Bool = true
    var onStateChange: ((Bool) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = true
        isExclusiveTouch = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isButtonEnabled else { return }
        onStateChange?(true)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        onStateChange?(false)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        onStateChange?(false)
    }
}

// MARK: - Complete Right Action Cluster (BOMB + FIRE)

struct TacticalActionCluster: View {
    let bombsCount: Int
    let isRegularLayout: Bool
    let onFireChanged: (Bool) -> Void
    let onBombTap: () -> Void

    var body: some View {
        let fireSize: CGFloat = isRegularLayout ? 106 : 90
        let bombSize: CGFloat = isRegularLayout ? 78 : 66

        HStack(alignment: .bottom, spacing: isRegularLayout ? 18 : 12) {
            TacticalActionButton(
                title: "BOMB",
                subtitle: "x\(bombsCount)",
                systemIcon: "flame.fill",
                diameter: bombSize,
                topColor: TacticalPalette.alertOrange,
                bottomColor: Color(red: 158 / 255, green: 46 / 255, blue: 0 / 255),
                borderColor: Color(red: 1.0, green: 0.74, blue: 0.28),
                isEnabled: bombsCount > 0,
                isHoldMode: false,
                onPressChanged: { triggered in
                    if triggered { onBombTap() }
                }
            )
            .offset(y: -10)

            TacticalActionButton(
                title: "FIRE",
                subtitle: "30MM",
                systemIcon: "scope",
                diameter: fireSize,
                topColor: TacticalPalette.fireRed,
                bottomColor: Color(red: 122 / 255, green: 18 / 255, blue: 14 / 255),
                borderColor: Color(red: 1.0, green: 0.56, blue: 0.45),
                isEnabled: true,
                isHoldMode: true,
                onPressChanged: onFireChanged
            )
        }
    }
}
