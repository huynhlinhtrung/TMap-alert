import Foundation
import CoreLocation

struct SpeedEvaluation {
    let rawGpsKmh: Double
    let smoothedKmh: Double
    let isSignalValid: Bool
    let alertLevel: AlertLevel
    let didEscalate: Bool
    let shouldRepeatCritical: Bool
}

final class SpeedFilter {
    private let maxAcceptableHorizontalAccuracy: Double = 65.0
    private let maxAcceptableSpeedAccuracyMps: Double = 6.5
    private let maxPlausibleScooterKmh: Double = 175.0

    private var lastBaseKmh: Double = 0
    private var lastDisplayKmh: Double = 0
    private var lastValidTimestamp: Date?
    private var lastCoordinateLocation: CLLocation?
    private var sustainStartTime: Date?
    private var lastCriticalPulseTime: Date?
    private(set) var currentAlertLevel: AlertLevel = .safe

    func reset() {
        lastBaseKmh = 0
        lastDisplayKmh = 0
        lastValidTimestamp = nil
        lastCoordinateLocation = nil
        sustainStartTime = nil
        lastCriticalPulseTime = nil
        currentAlertLevel = .safe
    }

    func resetAlertStateOnly() {
        sustainStartTime = nil
        lastCriticalPulseTime = nil
        currentAlertLevel = .safe
    }

    func process(
        rawSpeedMps: Double,
        speedAccuracyMps: Double = -1,
        horizontalAccuracy: Double,
        location: CLLocation? = nil,
        timestamp: Date,
        limit: SpeedLimit,
        toleranceKmh: Double,
        criticalOffsetKmh: Double,
        hysteresisDropKmh: Double,
        sustainSeconds: Double,
        calibrationPercent: Double = 0.0,
        enableAccelLead: Bool = true,
        criticalRepeatSeconds: Double = 2.5
    ) -> SpeedEvaluation {
        // Basic horizontal accuracy sanity check (relaxed for jacket pocket / trees)
        guard horizontalAccuracy >= 0,
              horizontalAccuracy <= maxAcceptableHorizontalAccuracy else {
            return SpeedEvaluation(
                rawGpsKmh: lastBaseKmh,
                smoothedKmh: lastDisplayKmh,
                isSignalValid: false,
                alertLevel: .safe,
                didEscalate: false,
                shouldRepeatCritical: false
            )
        }

        // Determine raw GPS speed:
        // 1) Prefer Apple CoreLocation Doppler speed directly (already hardware Kalman-filtered).
        // 2) Fallback to coordinate distance/dt during the first 1-2s of launch when speed == -1.
        var measuredKmh: Double?

        if rawSpeedMps >= 0 {
            let speedAccOK = (speedAccuracyMps < 0) || (speedAccuracyMps <= maxAcceptableSpeedAccuracyMps)
            let candidate = rawSpeedMps * 3.6
            if speedAccOK && candidate <= maxPlausibleScooterKmh {
                measuredKmh = candidate
            }
        } else if let currentLoc = location,
                  let prevLoc = lastCoordinateLocation,
                  horizontalAccuracy <= 18.0 {
            let dt = timestamp.timeIntervalSince(prevLoc.timestamp)
            if dt >= 0.25 && dt <= 2.5 {
                let dist = currentLoc.distance(from: prevLoc)
                let fallbackKmh = (dist / dt) * 3.6
                if fallbackKmh >= 3.0 && fallbackKmh <= 120.0 {
                    measuredKmh = fallbackKmh
                }
            }
        }

        if let currentLoc = location, horizontalAccuracy <= 25.0 {
            lastCoordinateLocation = currentLoc
        }

        guard let rawKmh = measuredKmh else {
            return SpeedEvaluation(
                rawGpsKmh: lastBaseKmh,
                smoothedKmh: lastDisplayKmh,
                isSignalValid: false,
                alertLevel: .safe,
                didEscalate: false,
                shouldRepeatCritical: false
            )
        }

        // Zero-lag adaptive response:
        // - When accelerating/braking (> 1.5 km/h change), use Doppler speed directly without EMA drag.
        // - When cruising steady (within +/- 1.5 km/h), apply light 0.75 blend to prevent digit jitter.
        let baseKmh: Double
        var leadKmh: Double = 0.0

        if let lastTime = lastValidTimestamp {
            let dt = timestamp.timeIntervalSince(lastTime)
            let delta = rawKmh - lastBaseKmh

            if abs(delta) <= 1.5 {
                baseKmh = 0.75 * rawKmh + 0.25 * lastBaseKmh
            } else {
                baseKmh = rawKmh
            }

            // Optional acceleration/deceleration lead to closely track scooter TFT without overshoot
            if enableAccelLead && dt >= 0.3 && dt <= 2.0 && rawKmh >= 6.0 {
                let accelKmhPerSec = delta / dt
                if delta > 1.5 && accelKmhPerSec >= 2.0 && accelKmhPerSec <= 25.0 {
                    leadKmh = min(accelKmhPerSec * 0.4, 3.5)
                } else if delta < -1.5 && accelKmhPerSec <= -2.0 && accelKmhPerSec >= -30.0 {
                    leadKmh = max(accelKmhPerSec * 0.35, -3.5)
                }
            }
        } else {
            baseKmh = rawKmh
        }

        let clampedBaseKmh = baseKmh < 2.0 ? 0.0 : baseKmh
        lastBaseKmh = clampedBaseKmh
        lastValidTimestamp = timestamp

        // Apply optional calibration % (e.g. +5% to match Honda SH160i TFT speedometer) + lead
        let calibrationFactor = 1.0 + (max(0.0, calibrationPercent) / 100.0)
        let effectiveKmh = clampedBaseKmh == 0.0
            ? 0.0
            : max(0.0, (clampedBaseKmh + leadKmh) * calibrationFactor)
        lastDisplayKmh = effectiveKmh

        let limitVal = Double(limit.rawValue)
        let warnThreshold = limitVal + toleranceKmh
        let critThreshold = limitVal + max(criticalOffsetKmh, toleranceKmh + 2.0)
        let safeResetThreshold = max(0, limitVal - hysteresisDropKmh)
        let critDropThreshold = critThreshold - 1.5

        let previousLevel = currentAlertLevel
        var newLevel = previousLevel

        switch previousLevel {
        case .safe:
            if effectiveKmh >= critThreshold {
                newLevel = .critical
                sustainStartTime = nil
            } else if effectiveKmh >= warnThreshold {
                if sustainSeconds <= 0.25 {
                    newLevel = .warning
                } else {
                    if sustainStartTime == nil { sustainStartTime = timestamp }
                    if timestamp.timeIntervalSince(sustainStartTime!) >= sustainSeconds {
                        newLevel = .warning
                    }
                }
            } else {
                sustainStartTime = nil
            }

        case .warning:
            if effectiveKmh >= critThreshold {
                newLevel = .critical
            } else if effectiveKmh <= safeResetThreshold {
                newLevel = .safe
                sustainStartTime = nil
            }

        case .critical:
            if effectiveKmh <= safeResetThreshold {
                newLevel = .safe
                sustainStartTime = nil
            } else if effectiveKmh <= critDropThreshold {
                newLevel = .warning
            }
        }

        currentAlertLevel = newLevel
        let didEscalate = newLevel > previousLevel

        var shouldRepeat = false
        if newLevel == .critical {
            if didEscalate {
                lastCriticalPulseTime = timestamp
            } else if let lastPulse = lastCriticalPulseTime {
                if timestamp.timeIntervalSince(lastPulse) >= criticalRepeatSeconds {
                    shouldRepeat = true
                    lastCriticalPulseTime = timestamp
                }
            } else {
                lastCriticalPulseTime = timestamp
            }
        } else {
            lastCriticalPulseTime = nil
        }

        return SpeedEvaluation(
            rawGpsKmh: clampedBaseKmh,
            smoothedKmh: effectiveKmh,
            isSignalValid: true,
            alertLevel: newLevel,
            didEscalate: didEscalate,
            shouldRepeatCritical: shouldRepeat
        )
    }
}
