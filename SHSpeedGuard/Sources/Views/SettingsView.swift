import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var controller: RideController

    var body: some View {
        NavigationStack {
            Form {
                Section("Chế độ đi phượt") {
                    Picker("Profile", selection: $controller.settings.profile) {
                        ForEach(RidingProfile.allCases) { profile in
                            Text(profile.shortTitle).tag(profile)
                        }
                    }
                    .pickerStyle(.inline)

                    Text(controller.settings.profile.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Ngưỡng cảnh báo & Chống báo ảo") {
                    Picker("Mặc định ngoài KDC", selection: $controller.settings.defaultOutsideLimit) {
                        ForEach(SpeedLimit.allCases) { limit in
                            Text("\(limit.rawValue) km/h").tag(limit)
                        }
                    }

                    Stepper(
                        "Dung sai mức 1: +\(Int(controller.settings.toleranceKmh)) km/h",
                        value: $controller.settings.toleranceKmh,
                        in: 0...5,
                        step: 1
                    )

                    Stepper(
                        "Mức cảnh báo gắt: +\(Int(controller.settings.criticalOffsetKmh)) km/h",
                        value: $controller.settings.criticalOffsetKmh,
                        in: 3...10,
                        step: 1
                    )

                    Picker("Báo sớm trước KDC", selection: $controller.settings.preAlertMeters) {
                        Text("200 m").tag(200.0)
                        Text("300 m").tag(300.0)
                        Text("500 m").tag(500.0)
                    }
                }

                Section("Kênh cảnh báo & Tiện ích") {
                    Toggle("Rung CoreHaptics mạnh", isOn: $controller.settings.enableHaptics)
                    Toggle("Giọng đọc tiếng Việt (TTS)", isOn: $controller.settings.enableVoiceTTS)
                    Toggle("Tiếng bíp tần số cao", isOn: $controller.settings.enableBeepSound)
                    Toggle("Nút tai nghe BT đổi 50/60/70", isOn: $controller.settings.enableHeadsetRemoteControl)
                    Toggle("Tự bật Pocket Mode (Đi 2 người)", isOn: $controller.settings.autoEnterPocketModeOnStart)
                }

                Section("Kiểm tra trước khi xuất phát") {
                    Button {
                        controller.alertService.testVibration(critical: false)
                    } label: {
                        Label("Test Rung Mức 1 (Nhẹ)", systemImage: "iphone.radiowaves.left.and.right")
                    }

                    Button {
                        controller.alertService.testVibration(critical: true)
                    } label: {
                        Label("Test Rung Mức 2 (Mạnh — Túi áo khoác)", systemImage: "waveform.path.ecg")
                            .foregroundStyle(.red)
                    }

                    Button {
                        controller.alertService.testVoice(limit: controller.activeLimit)
                    } label: {
                        Label("Test Giọng nói / Loa", systemImage: "speaker.wave.3.fill")
                    }
                }

                Section("Tự động bật theo Bluetooth SH160i 2027") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Cài 1 lần duy nhất trong app Phím tắt (Shortcuts) trên iPhone:")
                            .font(.subheadline.weight(.semibold))
                        Text("1. Mở Phím tắt → tab Tự động hóa → bấm dấu +.")
                        Text("2. Chọn Bluetooth → Thiết bị: chọn tên Bluetooth của SH160i → chọn \"Được kết nối\" + \"Chạy ngay lập tức\".")
                        Text("3. Chọn tác vụ \"Bắt đầu giám sát tốc độ\" của SH Speed Guard.")
                        Text("4. Tạo thêm 1 tự động hóa khi \"Ngắt kết nối\" SH160i → gọi \"Dừng giám sát tốc độ\".")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("Cài đặt")
        }
    }
}
