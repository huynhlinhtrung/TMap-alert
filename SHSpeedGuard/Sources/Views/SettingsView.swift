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

                Section("Hiệu chỉnh tốc độ & Độ nhạy") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Bù khớp đồng hồ xe")
                            Spacer()
                            Text(controller.settings.speedCalibrationPercent == 0
                                 ? "0% (GPS thật)"
                                 : String(format: "+%.1f%%", controller.settings.speedCalibrationPercent))
                                .fontWeight(.bold)
                                .foregroundStyle(.green)
                        }
                        Slider(value: $controller.settings.speedCalibrationPercent, in: 0...12, step: 0.5)

                        HStack(spacing: 8) {
                            Button("0% GPS") {
                                controller.settings.speedCalibrationPercent = 0
                            }
                            .buttonStyle(.bordered)
                            .font(.caption)

                            Button("+5% Sát SH") {
                                controller.settings.speedCalibrationPercent = 5
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)
                            .foregroundStyle(.black)
                            .font(.caption.weight(.bold))

                            Button("+8% Sớm") {
                                controller.settings.speedCalibrationPercent = 8
                            }
                            .buttonStyle(.bordered)
                            .font(.caption)
                        }

                        Text("Mặc định +5% để bám sát màn hình TFT của SH160i (sai số rất nhỏ khi chạy đều ga). Bạn có thể tinh chỉnh từng 0.5% cho khớp 1-1 với xe; dòng nhỏ dưới đồng hồ luôn hiện tốc độ GPS thật để đối chiếu.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Toggle("Bù trễ vệ tinh khi tăng/giảm ga", isOn: $controller.settings.enableAccelLead)
                }

                Section("Ngưỡng cảnh báo & Chống báo ảo") {
                    Picker("Mặc định ngoài KDC", selection: $controller.settings.defaultOutsideLimit) {
                        ForEach(SpeedLimit.allCases) { limit in
                            Text("\(limit.rawValue) km/h").tag(limit)
                        }
                    }

                    Stepper(
                        "Dung sai mức 1: \(controller.settings.toleranceKmh >= 0 ? "+" : "")\(Int(controller.settings.toleranceKmh)) km/h",
                        value: $controller.settings.toleranceKmh,
                        in: -3...5,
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
