import SwiftUI
import UIKit

// MARK: - 360° Multi-Touch Tactical Analog Joystick (Riveted Olive-Steel Compass Housing)

struct TacticalAnalogJoystickView: View {
    let diameter: CGFloat
    let onVectorChange: (CGVector) -> Void

    @State private var normalizedVector: CGVector = .zero

    private var maxThumbOffset: CGFloat {
        diameter * 0.30
    }

    var body: some View {
        let isActive = hypot(normalizedVector.dx, normalizedVector.dy) > 0.08

        ZStack {
            // Outer riveted tactical olive-green & steel armor housing
            RivetedArmorBackground(cornerRadius: 22, accentTopBand: false)

            // Recessed dark steel concave compass dish + puck
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(white: 0.08), TacticalPalette.armorSteel, TacticalPalette.steelDeep],
                            center: .center,
                            startRadius: 6,
                            endRadius: diameter * 0.50
                        )
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isActive ? TacticalPalette.alertOrange : TacticalPalette.desertSand.opacity(0.65),
                                lineWidth: 2.2
                            )
                    )
                    .shadow(color: .black.opacity(0.70), radius: 5, x: 0, y: 3)

                Circle()
                    .strokeBorder(TacticalPalette.desertSand.opacity(0.24), lineWidth: 1.0)
                    .padding(diameter * 0.16)

                Circle()
                    .strokeBorder(TacticalPalette.desertSand.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .padding(diameter * 0.30)

                cardinalTick(icon: "chevron.up", dx: 0, dy: -diameter * 0.39, active: normalizedVector.dy > 0.32)
                cardinalTick(icon: "chevron.down", dx: 0, dy: diameter * 0.39, active: normalizedVector.dy < -0.32)
                cardinalTick(icon: "chevron.left", dx: -diameter * 0.39, dy: 0, active: normalizedVector.dx < -0.32)
                cardinalTick(icon: "chevron.right", dx: diameter * 0.39, dy: 0, active: normalizedVector.dx > 0.32)

                Circle()
                    .fill(
                        RadialGradient(
                            colors: isActive
                                ? [Color(red: 1.0, green: 0.54, blue: 0.12), TacticalPalette.alertOrange, TacticalPalette.rustBrick]
                                : [Color(red: 108 / 255, green: 118 / 255, blue: 124 / 255), TacticalPalette.armorSteel, TacticalPalette.steelDeep],
                            center: .topLeading,
                            startRadius: 3,
                            endRadius: diameter * 0.24
                        )
                    )
                    .frame(width: diameter * 0.40, height: diameter * 0.40)
                    .overlay(
                        Circle()
                            .strokeBorder(isActive ? TacticalPalette.hudCream : TacticalPalette.desertSand.opacity(0.82), lineWidth: 2.2)
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(Color.black.opacity(0.45), lineWidth: 3)
                            .padding(6)
                    )
                    .shadow(color: .black.opacity(0.75), radius: 7, x: 0, y: 4)
                    .offset(
                        x: normalizedVector.dx * maxThumbOffset,
                        y: -normalizedVector.dy * maxThumbOffset
                    )

                AnalogStickTouchCatcher(maxRadius: maxThumbOffset) { vec in
                    normalizedVector = vec
                    onVectorChange(vec)
                }
            }
            .frame(width: diameter, height: diameter)
        }
        .frame(width: diameter + 18, height: diameter + 18)
        .accessibilityLabel("360 Tactical Steering Joystick")
    }

    private func cardinalTick(icon: String, dx: CGFloat, dy: CGFloat, active: Bool) -> some View {
        Image(systemName: icon)
            .font(.system(size: diameter * 0.105, weight: .black))
            .foregroundColor(active ? TacticalPalette.alertOrange : TacticalPalette.desertSand.opacity(0.75))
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

// MARK: - High-Gloss 3D Tactile Military Trigger Button (FIRE & BOMB)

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
            // Heavy armored collar base
            Circle()
                .fill(TacticalPalette.steelDeep)
                .overlay(Circle().strokeBorder(TacticalPalette.desertSand.opacity(0.65), lineWidth: 2))
                .shadow(color: .black.opacity(0.75), radius: 8, x: 0, y: 5)

            // 3D Glossy Tactile Cap
            Circle()
                .fill(
                    LinearGradient(
                        colors: isEnabled
                            ? (isPressed ? [bottomColor, topColor] : [topColor, bottomColor])
                            : [Color(white: 0.28).opacity(0.88), Color(white: 0.16).opacity(0.88)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .padding(5)
                .overlay(
                    // Specular glossy highlight arc on top hemisphere
                    Ellipse()
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(isEnabled ? 0.42 : 0.10), Color.clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: diameter * 0.62, height: diameter * 0.30)
                        .offset(y: -diameter * 0.22)
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            isEnabled ? borderColor.opacity(isPressed ? 1.0 : 0.92) : Color.gray.opacity(0.35),
                            lineWidth: 2.2
                        )
                        .padding(5)
                )
                .scaleEffect(isPressed ? 0.93 : 1.0)
                .offset(y: isPressed ? 2.5 : 0)

            VStack(spacing: 2) {
                Image(systemName: systemIcon)
                    .font(.system(size: diameter * 0.24, weight: .black))
                Text(title)
                    .font(.system(size: diameter * 0.16, weight: .black, design: .monospaced))
                    .tracking(0.8)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: diameter * 0.13, weight: .bold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.94))
                }
            }
            .foregroundColor(isEnabled ? .white : .white.opacity(0.35))
            .shadow(color: .black.opacity(0.55), radius: 2, x: 0, y: 1)
            .offset(y: isPressed ? 2.5 : 0)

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

// MARK: - Riveted Gunnery Action Console Pod (BOMB + FIRE)

struct TacticalActionCluster: View {
    let bombsCount: Int
    let isRegularLayout: Bool
    let onFireChanged: (Bool) -> Void
    let onBombTap: () -> Void

    var body: some View {
        let fireSize: CGFloat = isRegularLayout ? 104 : 88
        let bombSize: CGFloat = isRegularLayout ? 76 : 64

        HStack(alignment: .bottom, spacing: isRegularLayout ? 16 : 12) {
            TacticalActionButton(
                title: "BOMB",
                subtitle: "x\(bombsCount)",
                systemIcon: "flame.fill",
                diameter: bombSize,
                topColor: Color(red: 1.0, green: 0.48, blue: 0.06),
                bottomColor: Color(red: 162 / 255, green: 46 / 255, blue: 0 / 255),
                borderColor: Color(red: 1.0, green: 0.78, blue: 0.30),
                isEnabled: bombsCount > 0,
                isHoldMode: false,
                onPressChanged: { triggered in
                    if triggered { onBombTap() }
                }
            )
            .offset(y: -4)

            TacticalActionButton(
                title: "FIRE",
                subtitle: "30MM",
                systemIcon: "scope",
                diameter: fireSize,
                topColor: Color(red: 232 / 255, green: 42 / 255, blue: 32 / 255),
                bottomColor: Color(red: 128 / 255, green: 16 / 255, blue: 12 / 255),
                borderColor: Color(red: 1.0, green: 0.62, blue: 0.50),
                isEnabled: true,
                isHoldMode: true,
                onPressChanged: onFireChanged
            )
        }
        .padding(.horizontal, isRegularLayout ? 16 : 12)
        .padding(.vertical, isRegularLayout ? 14 : 11)
        .background(RivetedArmorBackground(cornerRadius: 22, accentTopBand: false))
    }
}
