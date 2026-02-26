import Foundation

public struct MixerUseCase {
    private let sessionProvider: any AudioSessionProviding
    private let gainController: any PerAppGainControlling
    private let settingsStore: any SettingsStoring

    public init(
        sessionProvider: any AudioSessionProviding,
        gainController: any PerAppGainControlling,
        settingsStore: any SettingsStoring
    ) {
        self.sessionProvider = sessionProvider
        self.gainController = gainController
        self.settingsStore = settingsStore
    }

    public func activeApps() -> [AudioApp] {
        sessionProvider.currentAudioApps()
    }

    public func applySavedState(to app: AudioApp) {
        guard let state = settingsStore.loadVolumeState(for: app.bundleID) else { return }
        if let current = gainController.gainState(for: state.bundleID), current == state {
            return
        }
        gainController.setGain(state.gain, for: state.bundleID)
        gainController.setMuted(state.isMuted, for: state.bundleID)
    }

    public func setGain(_ gain: Float, for app: AudioApp) {
        let clamped = max(0.0, min(gain, 1.0))
        if let current = gainController.gainState(for: app.bundleID),
           abs(current.gain - clamped) < 0.0001 {
            return
        }

        gainController.setGain(gain, for: app.bundleID)
        var state = gainController.gainState(for: app.bundleID) ?? VolumeState(bundleID: app.bundleID)
        state.gain = clamped
        settingsStore.saveVolumeState(state)
    }

    public func setMuted(_ muted: Bool, for app: AudioApp) {
        if let current = gainController.gainState(for: app.bundleID), current.isMuted == muted {
            return
        }

        gainController.setMuted(muted, for: app.bundleID)
        var state = gainController.gainState(for: app.bundleID) ?? VolumeState(bundleID: app.bundleID)
        state.isMuted = muted
        settingsStore.saveVolumeState(state)
    }

    public func outputDeviceDidChange() {
        gainController.outputDeviceDidChange()
    }
}
