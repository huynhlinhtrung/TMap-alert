import Foundation
import CoreLocation

struct GeofenceResult {
    let resolvedLimit: SpeedLimit
    let activeZone: SpeedZone?
    let upcomingZone: SpeedZone?
    let upcomingEdgeDistanceMeters: Double?
    let shouldTriggerPreAlert: Bool
    let isManualOverrideActive: Bool
    let didAutoSwitchLimit: Bool
}

final class GeofenceResolver {
    private static let outsideZoneKey = "__OUTSIDE_ROAD__"

    private var overriddenZoneKey: String?
    private var manualOverrideLimit: SpeedLimit?
    private var lastAppliedLimit: SpeedLimit?
    private var preAlertedZoneIDs: Set<String> = []

    func reset() {
        overriddenZoneKey = nil
        manualOverrideLimit = nil
        lastAppliedLimit = nil
        preAlertedZoneIDs.removeAll()
    }

    /// Manual override applies ONLY to the current Zone-ID (or outside road).
    /// Entering ANY new zone (even 30m ahead) immediately releases the override.
    func applyManualOverride(limit: SpeedLimit, currentActiveZone: SpeedZone?) {
        let key = currentActiveZone?.id ?? Self.outsideZoneKey
        overriddenZoneKey = key
        manualOverrideLimit = limit
        lastAppliedLimit = limit
    }

    func evaluate(
        location: CLLocation,
        zones: [SpeedZone],
        defaultOutsideLimit: SpeedLimit,
        preAlertMeters: Double
    ) -> GeofenceResult {
        var insideZones: [(zone: SpeedZone, centerDist: Double)] = []
        var nearestUpcoming: (zone: SpeedZone, edgeDist: Double)?

        for zone in zones {
            let centerDist = location.distance(from: zone.clLocation)
            let edgeDist = centerDist - zone.radiusMeters

            if edgeDist <= 0 {
                insideZones.append((zone, centerDist))
            } else {
                // Reset pre-alert flag once rider is comfortably far away from this zone
                if edgeDist > preAlertMeters + 250 {
                    preAlertedZoneIDs.remove(zone.id)
                }
                if edgeDist <= preAlertMeters {
                    if nearestUpcoming == nil || edgeDist < nearestUpcoming!.edgeDist {
                        nearestUpcoming = (zone, edgeDist)
                    }
                }
            }
        }

        // If overlapping multiple zones, choose the strictest (lowest speedLimit), tie-break by closest center
        let activeZone = insideZones.sorted { lhs, rhs in
            if lhs.zone.speedLimit != rhs.zone.speedLimit {
                return lhs.zone.speedLimit < rhs.zone.speedLimit
            }
            return lhs.centerDist < rhs.centerDist
        }.first?.zone

        let currentZoneKey = activeZone?.id ?? Self.outsideZoneKey

        // Zone-ID conflict resolution: clear manual override as soon as we enter a DIFFERENT zone
        if let overriddenKey = overriddenZoneKey, overriddenKey != currentZoneKey {
            overriddenZoneKey = nil
            manualOverrideLimit = nil
        }

        let resolvedLimit: SpeedLimit
        let isOverrideActive: Bool
        if let manual = manualOverrideLimit, overriddenZoneKey == currentZoneKey {
            resolvedLimit = manual
            isOverrideActive = true
        } else {
            resolvedLimit = activeZone?.limitEnum ?? defaultOutsideLimit
            isOverrideActive = false
        }

        let didAutoSwitch: Bool
        if let last = lastAppliedLimit {
            didAutoSwitch = (!isOverrideActive && last != resolvedLimit)
        } else {
            didAutoSwitch = false
        }
        lastAppliedLimit = resolvedLimit

        // Pre-alert trigger for upcoming zone (only fire once per approach)
        var shouldTriggerPreAlert = false
        if let upcoming = nearestUpcoming {
            if !preAlertedZoneIDs.contains(upcoming.zone.id) {
                preAlertedZoneIDs.insert(upcoming.zone.id)
                shouldTriggerPreAlert = true
            }
        }

        return GeofenceResult(
            resolvedLimit: resolvedLimit,
            activeZone: activeZone,
            upcomingZone: nearestUpcoming?.zone,
            upcomingEdgeDistanceMeters: nearestUpcoming?.edgeDist,
            shouldTriggerPreAlert: shouldTriggerPreAlert,
            isManualOverrideActive: isOverrideActive,
            didAutoSwitchLimit: didAutoSwitch
        )
    }
}
