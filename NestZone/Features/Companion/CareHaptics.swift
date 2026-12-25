import CoreHaptics
import OSLog

/// The two things `sensoryFeedback` cannot say: a pour that swells for as long
/// as it is held, and a cat's purr. Everything else stays with the system's.
///
/// The engine is made on first use and started for each pattern, so nothing
/// runs between gestures. Phones without haptics do nothing at all.
@MainActor
final class CareHaptics {
    private static let log = Logger(subsystem: "com.walhallaa.NestZone", category: "Nestie")
    private static let isSupported = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    private var engine: CHHapticEngine?
    private var player: (any CHHapticPatternPlayer)?

    /// Rises through the whole meter and then holds.
    func pour() {
        start {
            let length = PourOutcome.full
            let event = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2),
                ],
                relativeTime: 0, duration: length
            )
            let rise = CHHapticParameterCurve(
                parameterID: .hapticIntensityControl,
                controlPoints: [.init(relativeTime: 0, value: 0.25), .init(relativeTime: length, value: 0.8)],
                relativeTime: 0
            )
            return try CHHapticPattern(events: [event], parameterCurves: [rise])
        }
    }

    func purr() {
        // Twenty soft beats a second, for a second.
        let beats = (0..<22).map { index in
            CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: index.isMultiple(of: 2) ? 0.5 : 0.3),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.1),
                ],
                relativeTime: Double(index) * 0.048
            )
        }
        start { try CHHapticPattern(events: beats, parameters: []) }
    }

    func stop() {
        try? player?.stop(atTime: CHHapticTimeImmediate)
        player = nil
    }

    private func start(_ pattern: () throws -> CHHapticPattern) {
        guard Self.isSupported else { return }
        stop()
        do {
            let engine = try self.engine ?? makeEngine()
            self.engine = engine
            try engine.start()
            let player = try engine.makePlayer(with: pattern())
            try player.start(atTime: CHHapticTimeImmediate)
            self.player = player
        } catch {
            Self.log.error("haptics: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func makeEngine() throws -> CHHapticEngine {
        let engine = try CHHapticEngine()
        engine.isAutoShutdownEnabled = true
        // After the haptic server resets, the old engine and player are dead:
        // drop them, and the next gesture makes new ones.
        // CoreHaptics calls this on a queue of its own, so it must not carry
        // the main actor's isolation with it.
        engine.resetHandler = { @Sendable [weak self] in
            Task { @MainActor [weak self] in
                self?.player = nil
                self?.engine = nil
            }
        }
        return engine
    }
}
