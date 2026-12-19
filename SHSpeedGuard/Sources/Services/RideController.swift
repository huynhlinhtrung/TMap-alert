import Foundation
import CoreLocation
import UIKit

@MainActor
final class RideController: ObservableObject {
    static let shared = RideController()

    @Published var settings: AppSettings {
        didSet {
            settings.save()
            alertService.configureHeadsetRemoteControl(
                enabled: isRiding && settings.enableHeadsetRemoteControl
            )
        }
    }

    @Published private(set) var isRiding: Bool = false
    @Published var isPocketModeActive: Bool = false

    @Published private(set) var currentSpeedKmh: Double = 0
    @Published private(set) var rawGpsSpeedKmh: Double = 0
    @Published private(set) var isGPSSignalValid: Bool = true
    @Published private(set) var gpsAccuracyMeters: Double = -1
    @Published private(set) var activeLimit: SpeedLimit = .km60
    @Published private(set) var alertLevel: AlertLevel = .safe

    @Published private(set) var activeZone: SpeedZone?
    @Published private(set) var upcomingZone: SpeedZone?
    @Published private(set) var upcomingDistanceMeters: Double?
    @Published private(set) var isManualOverrideActive: Bool = false
    @Published private(set) var lastQuickPinMessage: String?

    let routeDatabase = RouteDatabase()
    let locationService = LocationService()
    let alertService = AlertService()

    private let speedFilter = SpeedFilter()
    private let geofenceResolver = GeofenceResolver()

    private init() {
        let loaded = AppSettings.load()
        self.settings = loaded
        self.activeLimit = loaded.defaultOutsideLimit

        locationService.onLocationUpdate = { [weak self] location in
            Task { @MainActor in
                self?.handleLocationUpdate(location)
            }
        }

        alertService.onRemoteNextLimit = { [weak self] in
            guard let self else { return }
            self.setManualLimit(self.activeLimit.next)
        }

        alertService.onRemotePrevLimit = { [weak self] in
            guard let self else { return }
            self.setManualLimit(self.activeLimit.previous)
        }
    }

    func startRide() {
        guard !isRiding else { return }
        speedFilter.reset()
        geofenceResolver.reset()
        activeLimit = settings.defaultOutsideLimit
        alertLevel = .safe
        isManualOverrideActive = false

        locationService.requestPermissions()
        locationService.startTracking()
        alertService.prepareAudioSession(active: true)
        alertService.configureHeadsetRemoteControl(enabled: settings.enableHeadsetRemoteControl)
        UIApplication.shared.isIdleTimerDisabled = true
        isRiding = true

        if settings.autoEnterPocketModeOnStart && settings.profile == .duoPocket {
            isPocketModeActive = true
        }
    }

    func stopRide() {
        guard isRiding else { return }
        locationService.stopTracking()
        alertService.configureHeadsetRemoteControl(enabled: false)
        alertService.prepareAudioSession(active: false)
        UIApplication.shared.isIdleTimerDisabled = false

        isRiding = false
        isPocketModeActive = false
        currentSpeedKmh = 0
        rawGpsSpeedKmh = 0
        alertLevel = .safe
        activeZone = nil
        upcomingZone = nil
        upcomingDistanceMeters = nil
        isManualOverrideActive = false
    }

    func toggleRide() {
        if isRiding {
            stopRide()
        } else {
            startRide()
        }
    }

    func setManualLimit(_ newLimit: SpeedLimit) {
        geofenceResolver.applyManualOverride(limit: newLimit, currentActiveZone: activeZone)
        activeLimit = newLimit
        isManualOverrideActive = true
        speedFilter.resetAlertStateOnly()
        alertLevel = .safe
        alertService.triggerLimitChangedConfirmation(
            limit: newLimit,
            automatic: false,
            settings: settings
        )
    }

    func quickPinCurrentLocation(kind: ZoneKind = .checkpoint, limit: SpeedLimit = .km50) {
        guard let location = locationService.lastLocation else {
            lastQuickPinMessage = "Chưa có tọa độ GPS để ghim."
            return
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm dd/MM"
        let zone = SpeedZone(
            id: "pin-\(UUID().uuidString.prefix(8))",
            name: "\(kind.title) (\(formatter.string(from: Date())))",
            route: "Ghim nhanh",
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            radiusMeters: kind == .checkpoint ? 600 : 1000,
            speedLimit: limit.rawValue,
            kind: kind,
            note: "Ghim trực tiếp trên đường đi."
        )
        routeDatabase.addZone(zone)
        alertService.testVibration(critical: false)
        lastQuickPinMessage = "Đã ghim \(kind.title) (\(limit.rawValue) km/h)"
    }

    private func handleLocationUpdate(_ location: CLLocation) {
        gpsAccuracyMeters = location.horizontalAccuracy

        // 1. Resolve offline Geofence + Zone-ID manual override
        let geo = geofenceResolver.evaluate(
            location: location,
            zones: routeDatabase.zones,
            defaultOutsideLimit: settings.defaultOutsideLimit,
            preAlertMeters: settings.preAlertMeters
        )

        activeZone = geo.activeZone
        upcomingZone = geo.upcomingZone
        upcomingDistanceMeters = geo.upcomingEdgeDistanceMeters
        isManualOverrideActive = geo.isManualOverrideActive

        if activeLimit != geo.resolvedLimit {
            activeLimit = geo.resolvedLimit
            speedFilter.resetAlertStateOnly()
            if geo.didAutoSwitchLimit {
                alertService.triggerLimitChangedConfirmation(
                    limit: geo.resolvedLimit,
                    automatic: true,
                    settings: settings
                )
            }
        }

        if geo.shouldTriggerPreAlert, let upcoming = geo.upcomingZone {
            alertService.triggerPreAlert(zone: upcoming, settings: settings)
        }

        // 2. Filter speed & evaluate Hysteresis
        let eval = speedFilter.process(
            rawSpeedMps: location.speed,
            speedAccuracyMps: location.speedAccuracy,
            horizontalAccuracy: location.horizontalAccuracy,
            location: location,
            timestamp: location.timestamp,
            limit: activeLimit,
            toleranceKmh: settings.toleranceKmh,
            criticalOffsetKmh: settings.criticalOffsetKmh,
            hysteresisDropKmh: settings.hysteresisDropKmh,
            sustainSeconds: settings.sustainSeconds,
            calibrationPercent: settings.speedCalibrationPercent,
            enableAccelLead: settings.enableAccelLead
        )

        isGPSSignalValid = eval.isSignalValid
        rawGpsSpeedKmh = eval.rawGpsKmh
        currentSpeedKmh = eval.smoothedKmh
        alertLevel = eval.alertLevel

        if eval.didEscalate || eval.shouldRepeatCritical {
            alertService.triggerSpeedAlert(
                level: eval.alertLevel,
                limit: activeLimit,
                settings: settings
            )
        }
    }
}
