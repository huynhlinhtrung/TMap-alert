import XCTest
import CoreLocation
@testable import SHSpeedGuard

final class SpeedEngineTests: XCTestCase {

    func testHysteresisPreventsFlickeringAroundLimit() {
        let filter = SpeedFilter()
        let t0 = Date(timeIntervalSince1970: 1_000_000)

        // Running at 53 km/h (above 50 + 2 tolerance) with sustain 1.5s -> should NOT trigger at 0s
        let r1 = filter.process(
            rawSpeedMps: 53.0 / 3.6,
            horizontalAccuracy: 5.0,
            timestamp: t0,
            limit: .km50,
            toleranceKmh: 2.0,
            criticalOffsetKmh: 5.0,
            hysteresisDropKmh: 3.0,
            sustainSeconds: 1.5,
            enableAccelLead: false
        )
        XCTAssertEqual(r1.alertLevel, .safe)

        // Still 53 km/h after 1.6s -> escalates to warning
        let r2 = filter.process(
            rawSpeedMps: 53.0 / 3.6,
            horizontalAccuracy: 5.0,
            timestamp: t0.addingTimeInterval(1.6),
            limit: .km50,
            toleranceKmh: 2.0,
            criticalOffsetKmh: 5.0,
            hysteresisDropKmh: 3.0,
            sustainSeconds: 1.5,
            enableAccelLead: false
        )
        XCTAssertEqual(r2.alertLevel, .warning)
        XCTAssertTrue(r2.didEscalate)

        // Drops slightly to 49 km/h (still above 50 - 3 = 47) -> stays warning (no flicker)
        let r3 = filter.process(
            rawSpeedMps: 49.0 / 3.6,
            horizontalAccuracy: 5.0,
            timestamp: t0.addingTimeInterval(2.6),
            limit: .km50,
            toleranceKmh: 2.0,
            criticalOffsetKmh: 5.0,
            hysteresisDropKmh: 3.0,
            sustainSeconds: 1.5,
            enableAccelLead: false
        )
        XCTAssertEqual(r3.alertLevel, .warning)

        // Drops to 44 km/h (below 47) -> resets to safe immediately
        let r4 = filter.process(
            rawSpeedMps: 44.0 / 3.6,
            horizontalAccuracy: 5.0,
            timestamp: t0.addingTimeInterval(3.6),
            limit: .km50,
            toleranceKmh: 2.0,
            criticalOffsetKmh: 5.0,
            hysteresisDropKmh: 3.0,
            sustainSeconds: 1.5,
            enableAccelLead: false
        )
        XCTAssertEqual(r4.alertLevel, .safe)
    }

    func testRapidThrottleAccelerationHasNoFreezeOrLag() {
        let filter = SpeedFilter()
        let t0 = Date(timeIntervalSince1970: 1_000_000)

        // 0 km/h -> 25 km/h -> 52 km/h -> 65 km/h in 3 seconds (hard SH160i twist)
        let s0 = filter.process(
            rawSpeedMps: 0,
            horizontalAccuracy: 8.0,
            timestamp: t0,
            limit: .km50,
            toleranceKmh: 0.0,
            criticalOffsetKmh: 4.0,
            hysteresisDropKmh: 2.5,
            sustainSeconds: 0.2
        )
        XCTAssertEqual(s0.smoothedKmh, 0.0, accuracy: 0.1)

        let s1 = filter.process(
            rawSpeedMps: 25.0 / 3.6,
            horizontalAccuracy: 8.0,
            timestamp: t0.addingTimeInterval(1.0),
            limit: .km50,
            toleranceKmh: 0.0,
            criticalOffsetKmh: 4.0,
            hysteresisDropKmh: 2.5,
            sustainSeconds: 0.2
        )
        XCTAssertGreaterThanOrEqual(s1.rawGpsKmh, 24.5)

        let s2 = filter.process(
            rawSpeedMps: 52.0 / 3.6,
            horizontalAccuracy: 8.0,
            timestamp: t0.addingTimeInterval(2.0),
            limit: .km50,
            toleranceKmh: 0.0,
            criticalOffsetKmh: 4.0,
            hysteresisDropKmh: 2.5,
            sustainSeconds: 0.2
        )
        XCTAssertGreaterThanOrEqual(s2.smoothedKmh, 52.0)
        XCTAssertGreaterThanOrEqual(s2.alertLevel, .warning)
    }

    func testLaunchFallbackWhenDopplerSpeedUnavailable() {
        let filter = SpeedFilter()
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        let loc1 = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: 11.20000, longitude: 107.35000),
            altitude: 100,
            horizontalAccuracy: 6.0,
            verticalAccuracy: 6.0,
            course: 0,
            speed: -1,
            timestamp: t0
        )
        // Moved ~4.2m in 1.0s (~15 km/h) while Doppler speed is still -1
        let loc2 = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: 11.200038, longitude: 107.35000),
            altitude: 100,
            horizontalAccuracy: 6.0,
            verticalAccuracy: 6.0,
            course: 0,
            speed: -1,
            timestamp: t0.addingTimeInterval(1.0)
        )

        _ = filter.process(
            rawSpeedMps: loc1.speed,
            horizontalAccuracy: loc1.horizontalAccuracy,
            location: loc1,
            timestamp: loc1.timestamp,
            limit: .km50,
            toleranceKmh: 0.0,
            criticalOffsetKmh: 4.0,
            hysteresisDropKmh: 2.5,
            sustainSeconds: 0.2
        )
        let res = filter.process(
            rawSpeedMps: loc2.speed,
            horizontalAccuracy: loc2.horizontalAccuracy,
            location: loc2,
            timestamp: loc2.timestamp,
            limit: .km50,
            toleranceKmh: 0.0,
            criticalOffsetKmh: 4.0,
            hysteresisDropKmh: 2.5,
            sustainSeconds: 0.2,
            enableAccelLead: false
        )
        XCTAssertTrue(res.isSignalValid)
        XCTAssertGreaterThan(res.smoothedKmh, 10.0)
        XCTAssertLessThan(res.smoothedKmh, 20.0)
    }

    func testHondaDashCalibrationPercent() {
        let filter = SpeedFilter()
        let res = filter.process(
            rawSpeedMps: 50.0 / 3.6,
            horizontalAccuracy: 5.0,
            timestamp: Date(),
            limit: .km50,
            toleranceKmh: 0.0,
            criticalOffsetKmh: 4.0,
            hysteresisDropKmh: 2.5,
            sustainSeconds: 0.2,
            calibrationPercent: 5.0,
            enableAccelLead: false
        )
        XCTAssertEqual(res.rawGpsKmh, 50.0, accuracy: 0.1)
        XCTAssertEqual(res.smoothedKmh, 52.5, accuracy: 0.1)
        XCTAssertEqual(res.alertLevel, .warning)
    }

    func testDecelerationLeadDropsCleanly() {
        let filter = SpeedFilter()
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        _ = filter.process(
            rawSpeedMps: 60.0 / 3.6,
            horizontalAccuracy: 5.0,
            timestamp: t0,
            limit: .km50,
            toleranceKmh: 0.0,
            criticalOffsetKmh: 4.0,
            hysteresisDropKmh: 2.5,
            sustainSeconds: 0.2,
            calibrationPercent: 5.0,
            enableAccelLead: true
        )
        let res = filter.process(
            rawSpeedMps: 48.0 / 3.6,
            horizontalAccuracy: 5.0,
            timestamp: t0.addingTimeInterval(1.0),
            limit: .km50,
            toleranceKmh: 0.0,
            criticalOffsetKmh: 4.0,
            hysteresisDropKmh: 2.5,
            sustainSeconds: 0.2,
            calibrationPercent: 5.0,
            enableAccelLead: true
        )
        XCTAssertEqual(res.rawGpsKmh, 48.0, accuracy: 0.1)
        XCTAssertLessThan(res.smoothedKmh, 48.0)
        XCTAssertEqual(res.alertLevel, .safe)
    }

    func testPoorGPSAccuracyIsRejectedSafely() {
        let filter = SpeedFilter()
        let result = filter.process(
            rawSpeedMps: 90.0 / 3.6,
            horizontalAccuracy: 85.0,
            timestamp: Date(),
            limit: .km50,
            toleranceKmh: 0.0,
            criticalOffsetKmh: 4.0,
            hysteresisDropKmh: 2.5,
            sustainSeconds: 0.2
        )
        XCTAssertFalse(result.isSignalValid)
        XCTAssertEqual(result.alertLevel, .safe)
    }

    func testZoneIDManualOverrideReleasesImmediatelyOnAdjacentZone() {
        let resolver = GeofenceResolver()

        // Two adjacent zones separated by only ~30m (typical Dong Nai dense signage)
        let zoneA = SpeedZone(
            id: "zone-a",
            name: "Biển A",
            route: "QL20",
            latitude: 11.2000,
            longitude: 107.3500,
            radiusMeters: 100,
            speedLimit: 50,
            kind: .residential,
            note: ""
        )
        let zoneB = SpeedZone(
            id: "zone-b",
            name: "Biển B",
            route: "QL20",
            latitude: 11.2022,
            longitude: 107.3500,
            radiusMeters: 100,
            speedLimit: 50,
            kind: .checkpoint,
            note: ""
        )

        let locInA = CLLocation(latitude: 11.2000, longitude: 107.3500)
        let res1 = resolver.evaluate(location: locInA, zones: [zoneA, zoneB], defaultOutsideLimit: .km60, preAlertMeters: 300)
        XCTAssertEqual(res1.resolvedLimit, .km50)
        XCTAssertEqual(res1.activeZone?.id, "zone-a")

        resolver.applyManualOverride(limit: .km60, currentActiveZone: res1.activeZone)
        let res2 = resolver.evaluate(location: locInA, zones: [zoneA, zoneB], defaultOutsideLimit: .km60, preAlertMeters: 300)
        XCTAssertEqual(res2.resolvedLimit, .km60)
        XCTAssertTrue(res2.isManualOverrideActive)

        let locInB = CLLocation(latitude: 11.2022, longitude: 107.3500)
        let res3 = resolver.evaluate(location: locInB, zones: [zoneA, zoneB], defaultOutsideLimit: .km60, preAlertMeters: 300)
        XCTAssertEqual(res3.activeZone?.id, "zone-b")
        XCTAssertEqual(res3.resolvedLimit, .km50)
        XCTAssertFalse(res3.isManualOverrideActive)
        XCTAssertTrue(res3.didAutoSwitchLimit)
    }
}
