import Foundation

struct SpeedEvaluation {
    let smoothedKmh: Double
    let isSignalValid: Bool
    let alertLevel: AlertLevel
    let didEscalate: Bool
    let shouldRepeatCritical: Bool
}

final class SpeedFilter {
    private let maxAcceptableAccuracy: Double = 22.0
    private let maxJumpKmhPerSecond: Double = 32.0
    private let emaAlpha: Double = 0.55

    private var lastSmoothedKmh: Double = 0
    private var lastValidTimestamp: Date?
    private var sustainStartTime: Date?
    private var lastCriticalPulseTime: Date?
    private(set) var currentAlertLevel: AlertLevel = .safe

    func reset() {
        lastSmoothedKmh = 0
        lastValidTimestamp = nil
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
        horizontalAccuracy: Double,
        timestamp: Date,
        limit: SpeedLimit,
        toleranceKmh: Double,
        criticalOffsetKmh: Double,
        hysteresisDropKmh: Double,
        sustainSeconds: Double,
        criticalRepeatSeconds: Double = 2.8
    ) -> SpeedEvaluation {
        // Reject poor GPS signal or invalid speed
        guard horizontalAccuracy >= 0,
              horizontalAccuracy <= maxAcceptableAccuracy,
              rawSpeedMps >= 0 else {
            return SpeedEvaluation(
                smoothedKmh: lastSmoothedKmh,
                isSignalValid: false,
                alertLevel: .safe,
                didEscalate: false,
                shouldRepeatCritical: false
            )
        }

        let rawKmh = rawSpeedMps * 3.6

        // Spike rejection when moving
        if let lastTime = lastValidTimestamp {
            let dt = max(timestamp.timeIntervalSince(lastTime), 0.25)
            let allowedDelta = max(maxJumpKmhPerSecond * dt, 18.0)
            if abs(rawKmh - lastSmoothedKmh) > allowedDelta && rawKmh > 20.0 {
                // Likely multipath GPS glitch under trees/overpass
                return SpeedEvaluation(
                    smoothedKmh: lastSmoothedKmh,
                    isSignalValid: true,
                    alertLevel: currentAlertLevel,
                    didEscalate: false,
                    shouldRepeatCritical: false
                )
            }
        }

        // Exponential Moving Average smoothing
        let smoothed: Double
        if lastValidTimestamp == nil {
            smoothed = rawKmh
        } else {
            smoothed = emaAlpha * rawKmh + (1.0 - emaAlpha) * lastSmoothedKmh
        }

        let clampedKmh = smoothed < 2.5 ? 0.0 : smoothed
        lastSmoothedKmh = clampedKmh
        lastValidTimestamp = timestamp

        let limitVal = Double(limit.rawValue)
        let warnThreshold = limitVal + toleranceKmh
        let critThreshold = limitVal + max(criticalOffsetKmh, toleranceKmh + 2.0)
        let safeResetThreshold = max(0, limitVal - hysteresisDropKmh)
        let critDropThreshold = critThreshold - 2.0

        let previousLevel = currentAlertLevel
        var newLevel = previousLevel

        switch previousLevel {
        case .safe:
            if clampedKmh >= critThreshold {
                if sustainStartTime == nil { sustainStartTime = timestamp }
                if timestamp.timeIntervalSince(sustainStartTime!) >= min(sustainSeconds, 1.0) {
                    newLevel = .critical
                }
            } else if clampedKmh >= warnThreshold {
                if sustainStartTime == nil { sustainStartTime = timestamp }
                if timestamp.timeIntervalSince(sustainStartTime!) >= sustainSeconds {
                    newLevel = .warning
                }
            } else {
                sustainStartTime = nil
            }

        case .warning:
            if clampedKmh >= critThreshold {
                newLevel = .critical
            } else if clampedKmh <= safeResetThreshold {
                newLevel = .safe
                sustainStartTime = nil
            }

        case .critical:
            if clampedKmh <= safeResetThreshold {
                newLevel = .safe
                sustainStartTime = nil
            } else if clampedKmh <= critDropThreshold {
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
            smoothedKmh: clampedKmh,
            isSignalValid: true,
            alertLevel: newLevel,
            didEscalate: didEscalate,
            shouldRepeatCritical: shouldRepeat
        )
    }
}
