import Foundation
import CoreLocation

enum SpeedLimit: Int, CaseIterable, Identifiable, Codable, Hashable {
    case km50 = 50
    case km60 = 60
    case km70 = 70

    var id: Int { rawValue }

    var label: String {
        "\(rawValue)"
    }

    var spokenLabel: String {
        "Giới hạn \(rawValue)"
    }

    var next: SpeedLimit {
        switch self {
        case .km50: return .km60
        case .km60: return .km70
        case .km70: return .km50
        }
    }

    var previous: SpeedLimit {
        switch self {
        case .km50: return .km70
        case .km60: return .km50
        case .km70: return .km60
        }
    }

    static func from(rawInt: Int) -> SpeedLimit {
        if rawInt <= 55 { return .km50 }
        if rawInt <= 65 { return .km60 }
        return .km70
    }
}

enum RidingProfile: String, CaseIterable, Identifiable, Codable {
    case soloHeadset = "solo_headset"
    case duoPocket = "duo_pocket"

    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .soloHeadset: return "Đi 1 mình (Tai nghe)"
        case .duoPocket: return "Đi 2 người (Rung + Loa)"
        }
    }

    var subtitle: String {
        switch self {
        case .soloHeadset:
            return "Đọc giọng nói TTS qua tai nghe Bluetooth, tự hạ nhỏ nhạc, hỗ trợ nút tai nghe đổi 50/60."
        case .duoPocket:
            return "Ưu tiên rung CoreHaptics mạnh (dùng Pocket Mode trong túi áo) + tùy chọn bíp loa ngoài."
        }
    }

    var iconName: String {
        switch self {
        case .soloHeadset: return "airpodspro"
        case .duoPocket: return "person.2.fill"
        }
    }
}

enum AlertLevel: Int, Comparable {
    case safe = 0
    case warning = 1
    case critical = 2

    static func < (lhs: AlertLevel, rhs: AlertLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

enum ZoneKind: String, CaseIterable, Identifiable, Codable {
    case residential
    case checkpoint
    case passWarning

    var id: String { rawValue }

    var title: String {
        switch self {
        case .residential: return "Khu dân cư"
        case .checkpoint: return "Điểm hay có chốt"
        case .passWarning: return "Đèo / Cua gắt"
        }
    }

    var iconName: String {
        switch self {
        case .residential: return "house.fill"
        case .checkpoint: return "exclamationmark.shield.fill"
        case .passWarning: return "road.lanes.curved.right"
        }
    }
}

struct SpeedZone: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var route: String
    var latitude: Double
    var longitude: Double
    var radiusMeters: Double
    var speedLimit: Int
    var kind: ZoneKind
    var note: String

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var clLocation: CLLocation {
        CLLocation(latitude: latitude, longitude: longitude)
    }

    var limitEnum: SpeedLimit {
        SpeedLimit.from(rawInt: speedLimit)
    }
}

struct RouteDataset: Codable {
    var version: Int
    var routeName: String
    var updatedAt: String
    var disclaimer: String
    var zones: [SpeedZone]
}

struct AppSettings: Codable, Equatable {
    var defaultOutsideLimit: SpeedLimit = .km60
    var toleranceKmh: Double = 0.0
    var criticalOffsetKmh: Double = 4.0
    var hysteresisDropKmh: Double = 2.5
    var sustainSeconds: Double = 0.2
    var preAlertMeters: Double = 300.0
    var speedCalibrationPercent: Double = 0.0
    var enableAccelLead: Bool = true
    var profile: RidingProfile = .duoPocket
    var enableVoiceTTS: Bool = true
    var enableBeepSound: Bool = true
    var enableHaptics: Bool = true
    var enableHeadsetRemoteControl: Bool = false
    var autoEnterPocketModeOnStart: Bool = false

    private static let storageKey = "sh_speed_guard_settings_v2"

    static func load() -> AppSettings {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return decoded
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}
