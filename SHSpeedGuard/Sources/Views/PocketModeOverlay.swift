import SwiftUI
import UIKit

struct PocketModeOverlay: View {
    @EnvironmentObject private var controller: RideController
    @State private var savedBrightness: CGFloat = 0.5
    @State private var holdProgress: CGFloat = 0.0
    @State private var isHolding = false
    @State private var holdTimer: Timer?

    private var activeBorderColor: Color {
        switch controller.alertLevel {
        case .safe: return Color.white.opacity(0.08)
        case .warning: return Color.orange.opacity(0.6)
        case .critical: return Color.red.opacity(0.85)
        }
    }

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            RoundedRectangle(cornerRadius: 36)
                .stroke(activeBorderColor, lineWidth: 4)
                .padding(8)
                .ignoresSafeArea()

            VStack(spacing: 20) {
                Spacer()

                Image(systemName: "lock.shield.fill")
                    .font(.title2)
                    .foregroundStyle(Color.white.opacity(0.25))

                Text("POCKET MODE — RUNG MẠNH ĐANG BẬT")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.white.opacity(0.3))

                Text("\(Int(controller.currentSpeedKmh.rounded())) / \(controller.activeLimit.rawValue) km/h")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(
                        controller.alertLevel == .safe
                            ? Color.white.opacity(0.28)
                            : (controller.alertLevel == .warning ? .orange : .red)
                    )

                if let zone = controller.activeZone {
                    Text(zone.name)
                        .font(.caption)
                        .foregroundStyle(Color.white.opacity(0.35))
                }

                Spacer()

                // Press-and-hold unlock to prevent accidental touches in jacket pocket
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.1))
                        .frame(width: 240, height: 54)

                    Capsule()
                        .fill(Color.green.opacity(0.75))
                        .frame(width: 240 * holdProgress, height: 54)

                    HStack {
                        Spacer()
                        Text(isHolding ? "Đang mở khóa..." : "Giữ 1.5s để mở khóa")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.white.opacity(0.65))
                        Spacer()
                    }
                    .frame(width: 240, height: 54)
                }
                .contentShape(Capsule())
                .onLongPressGesture(minimumDuration: 1.5, maximumDistance: 40) {
                    cancelHold()
                    controller.isPocketModeActive = false
                } onPressingChanged: { pressing in
                    if pressing {
                        startHold()
                    } else {
                        cancelHold()
                    }
                }
                .padding(.bottom, 40)
            }
        }
        .statusBarHidden(true)
        .onAppear {
            savedBrightness = currentScreenBrightness()
            setScreenBrightness(0.03)
        }
        .onDisappear {
            cancelHold()
            setScreenBrightness(savedBrightness)
        }
    }

    private func startHold() {
        isHolding = true
        holdProgress = 0
        holdTimer?.invalidate()
        let start = Date()
        holdTimer = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { _ in
            let elapsed = Date().timeIntervalSince(start)
            holdProgress = min(1.0, CGFloat(elapsed / 1.5))
        }
    }

    private func cancelHold() {
        isHolding = false
        holdTimer?.invalidate()
        holdTimer = nil
        holdProgress = 0
    }

    private func currentScreenBrightness() -> CGFloat {
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
            return scene.screen.brightness
        }
        return UIScreen.main.brightness
    }

    private func setScreenBrightness(_ value: CGFloat) {
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
            scene.screen.brightness = value
        } else {
            UIScreen.main.brightness = value
        }
    }
}
