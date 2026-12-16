import AppIntents

enum SpeedLimitAppOption: String, AppEnum {
    case km50
    case km60
    case km70

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Giới hạn tốc độ"

    static var caseDisplayRepresentations: [SpeedLimitAppOption: DisplayRepresentation] = [
        .km50: "50 km/h (Khu dân cư)",
        .km60: "60 km/h (Ngoài KDC)",
        .km70: "70 km/h (Đường đôi)"
    ]

    var toSpeedLimit: SpeedLimit {
        switch self {
        case .km50: return .km50
        case .km60: return .km60
        case .km70: return .km70
        }
    }
}

struct StartRideIntent: AppIntent {
    static var title: LocalizedStringResource = "Bắt đầu giám sát tốc độ"
    static var description = IntentDescription(
        "Mở SH Speed Guard và tự động bật đo tốc độ GPS (dùng gắn vào Bluetooth SH160i trên Apple Shortcuts)."
    )
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            RideController.shared.startRide()
        }
        return .result(dialog: "Đã bật giám sát tốc độ SH Speed Guard.")
    }
}

struct StopRideIntent: AppIntent {
    static var title: LocalizedStringResource = "Dừng giám sát tốc độ"
    static var description = IntentDescription("Tắt đo GPS khi xuống xe SH160i để tiết kiệm pin.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            RideController.shared.stopRide()
        }
        return .result(dialog: "Đã tắt giám sát tốc độ.")
    }
}

struct SetSpeedLimitIntent: AppIntent {
    static var title: LocalizedStringResource = "Đổi giới hạn tốc độ"
    static var description = IntentDescription("Chuyển nhanh giới hạn tốc độ sang 50, 60 hoặc 70 km/h.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Mức tốc độ")
    var limit: SpeedLimitAppOption

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let targetLimit = limit.toSpeedLimit
        await MainActor.run {
            RideController.shared.setManualLimit(targetLimit)
        }
        return .result(dialog: "Đã chuyển giới hạn \(targetLimit.rawValue) km/h.")
    }
}

struct SHSpeedGuardShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartRideIntent(),
            phrases: [
                "Bắt đầu giám sát tốc độ với \(.applicationName)",
                "Bật chạy xe trên \(.applicationName)"
            ],
            shortTitle: "Bắt đầu chạy xe",
            systemImageName: "speedometer"
        )
        AppShortcut(
            intent: StopRideIntent(),
            phrases: [
                "Dừng giám sát tốc độ với \(.applicationName)",
                "Tắt chạy xe trên \(.applicationName)"
            ],
            shortTitle: "Dừng chạy xe",
            systemImageName: "stop.circle.fill"
        )
    }
}
