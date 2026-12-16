import XCTest
import CoreLocation
@testable import SHSpeedGuard

final class SpeedEngineTests: XCTestCase {

    func testHysteresisPreventsFlickeringAroundLimit() {
        let filter = SpeedFilter()
        let t0 = Date(timeIntervalSince1970: 1_000_000)

        // Running at 53 km/h (above 50 + 2 tolerance) for 0.5s -> should NOT trigger yet (sustain 1.5s)
        let r1 = filter.process(
            rawSpeedMps: 53.0 / 3.6,
            horizontalAccuracy: 5.0,
            timestamp: t0,
            limit: .km50,
            toleranceKmh: 2.0,
            criticalOffsetKmh: 5.0,
            hysteresisDropKmh: 3.0,
            sustainSeconds: 1.5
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
            sustainSeconds: 1.5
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
            sustainSeconds: 1.5
        )
        XCTAssertEqual(r3.alertLevel, .warning)

        // Drops to 44 km/h (smoothed drops below 47) -> resets to safe
        _ = filter.process(
            rawSpeedMps: 42.0 / 3.6,
            horizontalAccuracy: 5.0,
            timestamp: t0.addingTimeInterval(3.6),
            limit: .km50,
            toleranceKmh: 2.0,
            criticalOffsetKmh: 5.0,
            hysteresisDropKmh: 3.0,
            sustainSeconds: 1.5
        )
        let r4 = filter.process(
            rawSpeedMps: 42.0 / 3.6,
            horizontalAccuracy: 5.0,
            timestamp: t0.addingTimeInterval(4.6),
            limit: .km50,
            toleranceKmh: 2.0,
            criticalOffsetKmh: 5.0,
            hysteresisDropKmh: 3.0,
            sustainSeconds: 1.5
        )
        XCTAssertEqual(r4.alertLevel, .safe)
    }

    func testPoorGPSAccuracyIsRejectedSafely() {
        let filter = SpeedFilter()
        let result = filter.process(
            rawSpeedMps: 90.0 / 3.6,
            horizontalAccuracy: 45.0,
            timestamp: Date(),
            limit: .km50,
            toleranceKmh: 2.0,
            criticalOffsetKmh: 5.0,
            hysteresisDropKmh: 3.0,
            sustainSeconds: 1.5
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
            latitude: 11.2022, // ~244m north of A center -> edge gap ~44m
            longitude: 107.3500,
            radiusMeters: 100,
            speedLimit: 50,
            kind: .checkpoint,
            note: ""
        )

        // 1. Inside Zone A -> auto 50
        let locInA = CLLocation(latitude: 11.2000, longitude: 107.3500)
        let res1 = resolver.evaluate(location: locInA, zones: [zoneA, zoneB], defaultOutsideLimit: .km60, preAlertMeters: 300)
        XCTAssertEqual(res1.resolvedLimit, .km50)
        XCTAssertEqual(res1.activeZone?.id, "zone-a")

        // 2. Rider overrides to 60 inside Zone A
        resolver.applyManualOverride(limit: .km60, currentActiveZone: res1.activeZone)
        let res2 = resolver.evaluate(location: locInA, zones: [zoneA, zoneB], defaultOutsideLimit: .km60, preAlertMeters: 300)
        XCTAssertEqual(res2.resolvedLimit, .km60)
        XCTAssertTrue(res2.isManualOverrideActive)

        // 3. Rider moves immediately into Zone B (even 2 seconds later, no 60s lock!)
        let locInB = CLLocation(latitude: 11.2022, longitude: 107.3500)
        let res3 = resolver.evaluate(location: locInB, zones: [zoneA, zoneB], defaultOutsideLimit: .km60, preAlertMeters: 300)
        XCTAssertEqual(res3.activeZone?.id, "zone-b")
        XCTAssertEqual(res3.resolvedLimit, .km50)
        XCTAssertFalse(res3.isManualOverrideActive)
        XCTAssertTrue(res3.didAutoSwitchLimit)
    }
}
