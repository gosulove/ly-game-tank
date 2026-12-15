import SwiftUI
import UIKit

// MARK: - Multi-Touch Native 2.5D Circular Tactical D-Pad

struct TacticalDPadView: View {
    let diameter: CGFloat
    let onDirectionChange: (Direction?) -> Void

    @State private var activeDirection: Direction?

    var body: some View {
        ZStack {
            // Outer armored steel bezel
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(white: 0.22), TacticalPalette.steelDeep],
                        center: .topLeading,
                        startRadius: 8,
                        endRadius: diameter * 0.6
                    )
                )
                .overlay(
                    Circle()
                        .strokeBorder(TacticalPalette.steelBorder, lineWidth: 2.5)
                )
                .shadow(color: .black.opacity(0.65), radius: 8, x: 0, y: 5)

            // Crosshair tactical ring markings
            Circle()
                .strokeBorder(TacticalPalette.desertSand.opacity(0.22), lineWidth: 1)
                .padding(diameter * 0.14)

            // 2.5D Raised Cross Pad Arms
            dpadArm(direction: .up)
            dpadArm(direction: .down)
            dpadArm(direction: .left)
            dpadArm(direction: .right)

            // Center tactile pivot cap
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(white: 0.26), Color(white: 0.10)],
                        center: .topLeading,
                        startRadius: 2,
                        endRadius: diameter * 0.16
                    )
                )
                .frame(width: diameter * 0.24, height: diameter * 0.24)
                .overlay(
                    Circle().strokeBorder(TacticalPalette.desertSand.opacity(0.45), lineWidth: 1.2)
                )

            // Native UIKit touch catcher for instantaneous slide-switching & rock-solid multi-touch
            DPadTouchCatcher { newDir in
                if activeDirection != newDir {
                    activeDirection = newDir
                    onDirectionChange(newDir)
                }
            }
        }
        .frame(width: diameter, height: diameter)
        .accessibilityLabel("Directional Pad")
    }

    @ViewBuilder
    private func dpadArm(direction: Direction) -> some View {
        let isActive = activeDirection == direction
        let armW = diameter * 0.30
        let armL = diameter * 0.34
        let offsetDist = diameter * 0.27

        let dx: CGFloat = (direction == .right ? offsetDist : (direction == .left ? -offsetDist : 0))
        let dy: CGFloat = (direction == .down ? offsetDist : (direction == .up ? -offsetDist : 0))
        let isVertical = (direction == .up || direction == .down)

        let chevronName: String = {
            switch direction {
            case .up:    return "chevron.up"
            case .down:  return "chevron.down"
            case .left:  return "chevron.left"
            case .right: return "chevron.right"
            }
        }()

        ZStack {
            RoundedRectangle(cornerRadius: 7)
                .fill(
                    LinearGradient(
                        colors: isActive
                            ? [TacticalPalette.alertOrange, TacticalPalette.rustBrick]
                            : [Color(red: 58 / 255, green: 66 / 255, blue: 70 / 255), TacticalPalette.armorSteel],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(
                            isActive ? TacticalPalette.hudCream : TacticalPalette.steelBorder.opacity(0.8),
                            lineWidth: isActive ? 1.8 : 1.0
                        )
                )
                .shadow(color: .black.opacity(isActive ? 0.25 : 0.55), radius: isActive ? 1 : 3, x: 0, y: isActive ? 1 : 3)

            Image(systemName: chevronName)
                .font(.system(size: diameter * 0.13, weight: .heavy))
                .foregroundColor(isActive ? .white : TacticalPalette.desertSand)
        }
        .frame(width: isVertical ? armW : armL, height: isVertical ? armL : armW)
        .offset(x: dx, y: dy + (isActive ? 1.5 : 0))
    }
}

private struct DPadTouchCatcher: UIViewRepresentable {
    let onDirectionChange: (Direction?) -> Void

    func makeUIView(context: Context) -> DPadTouchUIView {
        let view = DPadTouchUIView()
        view.onDirectionChange = onDirectionChange
        return view
    }

    func updateUIView(_ uiView: DPadTouchUIView, context: Context) {
        uiView.onDirectionChange = onDirectionChange
    }
}

private final class DPadTouchUIView: UIView {
    var onDirectionChange: ((Direction?) -> Void)?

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
        guard let touch = touches.first else { return }
        emitDirection(for: touch.location(in: self))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        emitDirection(for: touch.location(in: self))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        onDirectionChange?(nil)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        onDirectionChange?(nil)
    }

    private func emitDirection(for point: CGPoint) {
        let cx = bounds.midX
        let cy = bounds.midY
        let dx = point.x - cx
        let dy = point.y - cy
        let deadZone = min(bounds.width, bounds.height) * 0.08
        if hypot(dx, dy) < deadZone {
            onDirectionChange?(nil)
            return
        }
        if abs(dx) >= abs(dy) {
            onDirectionChange?(dx > 0 ? .right : .left)
        } else {
            onDirectionChange?(dy > 0 ? .down : .up)
        }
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
            // Armored base housing shadow
            Circle()
                .fill(TacticalPalette.steelDeep)
                .overlay(Circle().strokeBorder(TacticalPalette.steelBorder, lineWidth: 2))
                .shadow(color: .black.opacity(0.65), radius: 8, x: 0, y: 5)

            // 3D Raised tactile cap
            Circle()
                .fill(
                    LinearGradient(
                        colors: isEnabled
                            ? (isPressed ? [bottomColor, topColor] : [topColor, bottomColor])
                            : [Color(white: 0.28), Color(white: 0.16)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .padding(5)
                .overlay(
                    Circle()
                        .strokeBorder(
                            isEnabled ? borderColor.opacity(isPressed ? 1.0 : 0.85) : Color.gray.opacity(0.35),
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

// MARK: - Complete Tactical Action Cluster (BOMB + FIRE)

struct TacticalActionCluster: View {
    let bombsCount: Int
    let isRegularLayout: Bool
    let onFireChanged: (Bool) -> Void
    let onBombTap: () -> Void

    var body: some View {
        let fireSize: CGFloat = isRegularLayout ? 104 : 88
        let bombSize: CGFloat = isRegularLayout ? 78 : 66

        HStack(alignment: .bottom, spacing: isRegularLayout ? 18 : 14) {
            TacticalActionButton(
                title: "BOMB",
                subtitle: "x\(bombsCount)",
                systemIcon: "flame.fill",
                diameter: bombSize,
                topColor: TacticalPalette.alertOrange,
                bottomColor: Color(red: 158 / 255, green: 46 / 255, blue: 0 / 255),
                borderColor: Color(red: 1.0, green: 0.72, blue: 0.25),
                isEnabled: bombsCount > 0,
                isHoldMode: false,
                onPressChanged: { triggered in
                    if triggered { onBombTap() }
                }
            )
            .offset(y: -8)

            TacticalActionButton(
                title: "FIRE",
                subtitle: "30MM",
                systemIcon: "scope",
                diameter: fireSize,
                topColor: TacticalPalette.fireRed,
                bottomColor: Color(red: 120 / 255, green: 18 / 255, blue: 14 / 255),
                borderColor: Color(red: 1.0, green: 0.56, blue: 0.45),
                isEnabled: true,
                isHoldMode: true,
                onPressChanged: onFireChanged
            )
        }
    }
}
