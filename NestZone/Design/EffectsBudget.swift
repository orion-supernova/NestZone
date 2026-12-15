import Foundation
import Observation

/// How much ambient motion the phone can afford right now.
///
/// In Low Power Mode, or when the phone runs hot, the drawings that move on
/// their own (Nestie's scene, the ceremony petals) drop to a lower frame rate
/// instead of stopping: every frame is drawn from the clock, so it is fewer
/// frames, not slower motion, and nothing jumps when the budget comes back.
/// Reading `saver` inside a `body` is what subscribes that view to the change.
@MainActor
@Observable
public final class EffectsBudget {
    public static let shared = EffectsBudget()

    public private(set) var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    public private(set) var isHot = EffectsBudget.hot(ProcessInfo.processInfo.thermalState)

    /// Low Power Mode or a hot phone: ambient drawings go easy.
    public var saver: Bool { isLowPower || isHot }

    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    private init() {
        // Both are posted on whatever thread noticed the change.
        for name in [Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            })
        }
    }

    /// The frame interval for `fps` frames a second, a touch under the beat.
    ///
    /// `TimelineView` waits *at least* the interval, so asking for exactly a
    /// thirtieth lets display jitter push a frame onto the next vsync and the
    /// motion stutters at an uneven 20–30. Ask for a rate that divides 60
    /// (60, 30, 20, 15) and this lands every frame on its beat.
    public static func interval(fps: Double) -> Double { 0.9 / fps }

    private func refresh() {
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let hot = Self.hot(ProcessInfo.processInfo.thermalState)
        if lowPower != isLowPower { isLowPower = lowPower }
        if hot != isHot { isHot = hot }
    }

    private static func hot(_ state: ProcessInfo.ThermalState) -> Bool {
        state == .serious || state == .critical
    }
}
