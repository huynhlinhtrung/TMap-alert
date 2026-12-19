import SwiftUI

struct RidingDashboardView: View {
    @EnvironmentObject private var controller: RideController
    @State private var showQuickPinSheet = false

    private var statusColor: Color {
        guard controller.isRiding else { return .gray }
        switch controller.alertLevel {
        case .safe: return .green
        case .warning: return .orange
        case .critical: return .red
        }
    }

    private var backgroundTint: Color {
        guard controller.isRiding else { return .black }
        switch controller.alertLevel {
        case .safe: return Color.black
        case .warning: return Color.orange.opacity(0.18)
        case .critical: return Color.red.opacity(0.32)
        }
    }

    var body: some View {
        ZStack {
            backgroundTint
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.25), value: controller.alertLevel)

            VStack(spacing: 14) {
                topStatusBar

                // Speed Display Hero
                VStack(spacing: 6) {
                    Text("\(Int(controller.currentSpeedKmh.rounded()))")
                        .font(.system(size: 112, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(statusColor)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)

                    if controller.settings.speedCalibrationPercent > 0 {
                        Text(String(
                            format: "km/h (+%.1f%% đồng hồ xe • GPS thật: %d)",
                            controller.settings.speedCalibrationPercent,
                            Int(controller.rawGpsSpeedKmh.rounded())
                        ))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("km/h (Chuẩn GPS / CSGT)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    zoneInfoBanner
                        .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: 24)
                        .fill(Color(.secondarySystemBackground).opacity(0.45))
                        .overlay(
                            RoundedRectangle(cornerRadius: 24)
                                .stroke(statusColor.opacity(controller.isRiding ? 0.85 : 0.25), lineWidth: 2)
                        )
                )

                // Giant Glove-Friendly 50 | 60 | 70 Selector
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("GIỚI HẠN HIỆN TẠI (CHỌN NHANH)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if controller.isManualOverrideActive {
                            Text("Đang chọn tay")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.blue.opacity(0.25)))
                                .foregroundStyle(.cyan)
                        }
                    }

                    HStack(spacing: 12) {
                        ForEach(SpeedLimit.allCases) { limit in
                            limitButton(limit)
                        }
                    }
                }

                // Control Actions
                HStack(spacing: 12) {
                    Button {
                        controller.toggleRide()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: controller.isRiding ? "stop.fill" : "play.fill")
                            Text(controller.isRiding ? "Dừng" : "Bắt đầu chạy")
                                .fontWeight(.bold)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 58)
                        .background(controller.isRiding ? Color.red : Color.green)
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }

                    Button {
                        if controller.isRiding {
                            controller.isPocketModeActive = true
                        }
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: "lock.iphone")
                                .font(.title3)
                            Text("Túi áo")
                                .font(.caption2.weight(.semibold))
                        }
                        .frame(width: 78, height: 58)
                        .background(controller.isRiding ? Color.indigo : Color.gray.opacity(0.25))
                        .foregroundStyle(controller.isRiding ? .white : .secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .disabled(!controller.isRiding)

                    Button {
                        showQuickPinSheet = true
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: "mappin.and.ellipse")
                                .font(.title3)
                            Text("Ghim")
                                .font(.caption2.weight(.semibold))
                        }
                        .frame(width: 70, height: 58)
                        .background(Color.orange.opacity(0.25))
                        .foregroundStyle(.orange)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                }

                if let pinMsg = controller.lastQuickPinMessage {
                    Text(pinMsg)
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .confirmationDialog("Ghim tọa độ hiện tại", isPresented: $showQuickPinSheet, titleVisibility: .visible) {
            Button("Ghim điểm hay có chốt (50 km/h)") {
                controller.quickPinCurrentLocation(kind: .checkpoint, limit: .km50)
            }
            Button("Ghim Khu dân cư mới (50 km/h)") {
                controller.quickPinCurrentLocation(kind: .residential, limit: .km50)
            }
            Button("Ghim đoạn đèo / cua gắt (50 km/h)") {
                controller.quickPinCurrentLocation(kind: .passWarning, limit: .km50)
            }
            Button("Hủy", role: .cancel) {}
        }
    }

    private var topStatusBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Circle()
                    .fill(gpsDotColor)
                    .frame(width: 9, height: 9)
                Text(gpsStatusText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color(.secondarySystemBackground).opacity(0.7)))

            Spacer()

            Button {
                controller.settings.profile =
                    controller.settings.profile == .soloHeadset ? .duoPocket : .soloHeadset
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: controller.settings.profile.iconName)
                    Text(controller.settings.profile == .soloHeadset ? "1 người (BT)" : "2 người (Rung)")
                }
                .font(.caption.weight(.bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.blue.opacity(0.25)))
                .foregroundStyle(.white)
            }
        }
    }

    private var gpsDotColor: Color {
        guard controller.isRiding else { return .gray }
        return controller.isGPSSignalValid ? .green : .orange
    }

    private var gpsStatusText: String {
        guard controller.isRiding else { return "GPS chờ" }
        if !controller.isGPSSignalValid {
            return "GPS yếu"
        }
        if controller.gpsAccuracyMeters > 0 {
            return "GPS ±\(Int(controller.gpsAccuracyMeters.rounded()))m"
        }
        return "GPS Offline"
    }

    @ViewBuilder
    private var zoneInfoBanner: some View {
        if let zone = controller.activeZone {
            HStack(spacing: 6) {
                Image(systemName: zone.kind.iconName)
                    .foregroundStyle(.orange)
                Text("Trong vùng: \(zone.name)")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.orange.opacity(0.2)))
        } else if let upcoming = controller.upcomingZone,
                  let dist = controller.upcomingDistanceMeters {
            HStack(spacing: 6) {
                Image(systemName: "bell.badge.fill")
                    .foregroundStyle(.yellow)
                Text("Sắp tới \(upcoming.name) (\(Int(dist.rounded()))m)")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.yellow.opacity(0.2)))
        } else {
            Text(controller.isRiding ? "Ngoài khu dân cư — Geofence Offline đang chạy" : "Bấm Bắt đầu chạy hoặc kết nối SH160i")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func limitButton(_ limit: SpeedLimit) -> some View {
        let isSelected = controller.activeLimit == limit
        return Button {
            controller.setManualLimit(limit)
        } label: {
            VStack(spacing: 4) {
                Text(limit.label)
                    .font(.system(size: 38, weight: .black, design: .rounded))
                Text(limit == .km50 ? "KDC" : (limit == .km60 ? "Ngoài KDC" : "Đường đôi"))
                    .font(.caption2.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 92)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(isSelected ? Color.red : Color(.secondarySystemBackground).opacity(0.7))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(isSelected ? Color.white : Color.gray.opacity(0.35), lineWidth: isSelected ? 3 : 1)
                    )
            )
            .foregroundStyle(.white)
        }
    }
}
