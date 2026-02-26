import Foundation

public final class PerAppGainController: PerAppGainControlling {
    private var stateByBundleID: [String: VolumeState] = [:]
    private var tapMixEngineStorage: AnyObject?

    public init() {}

    public func setGain(_ gain: Float, for bundleID: String) {
        var state = stateByBundleID[bundleID] ?? VolumeState(bundleID: bundleID)
        let clampedGain = max(0.0, min(gain, 1.0))
        state.gain = clampedGain
        if clampedGain > 0.0001 {
            state.isMuted = false
        }
        stateByBundleID[bundleID] = state

        if #available(macOS 14.2, *) {
            tapMixEngine().setGain(state.isMuted ? 0.0 : clampedGain, for: bundleID)
        }
    }

    public func setMuted(_ muted: Bool, for bundleID: String) {
        var state = stateByBundleID[bundleID] ?? VolumeState(bundleID: bundleID)
        state.isMuted = muted
        stateByBundleID[bundleID] = state

        if #available(macOS 14.2, *) {
            tapMixEngine().setMuted(muted, for: bundleID)
        }
    }

    public func gainState(for bundleID: String) -> VolumeState? {
        stateByBundleID[bundleID]
    }

    public func outputDeviceDidChange() {
        if #available(macOS 14.2, *) {
            tapMixEngine().outputDeviceDidChange()
        }
    }

    deinit {
        if #available(macOS 14.2, *) {
            tapMixEngine().stop()
        }
    }

    @available(macOS 14.2, *)
    private func tapMixEngine() -> TapMixEngine {
        if let engine = tapMixEngineStorage as? TapMixEngine {
            return engine
        }
        let engine = TapMixEngine()
        tapMixEngineStorage = engine
        return engine
    }
}
