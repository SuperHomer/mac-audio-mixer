import Foundation

@MainActor
public final class MixerViewModel: ObservableObject {
    @Published public private(set) var apps: [AudioApp] = []
    @Published public private(set) var volumeByBundleID: [String: VolumeState] = [:]
    @Published public private(set) var outputDevices: [OutputDevice] = []
    @Published public private(set) var selectedOutputDeviceID: String?
    @Published public private(set) var errorMessage: String?

    private let useCase: MixerUseCase
    private let sessionProvider: any AudioSessionProviding
    private let settingsStore: any SettingsStoring
    private let router: (any DeviceRoutingControlling)?

    public init(
        useCase: MixerUseCase,
        sessionProvider: any AudioSessionProviding,
        settingsStore: any SettingsStoring,
        router: (any DeviceRoutingControlling)? = nil
    ) {
        self.useCase = useCase
        self.sessionProvider = sessionProvider
        self.settingsStore = settingsStore
        self.router = router
    }

    public func start() {
        refreshOutputDevices()
        apps = useCase.activeApps()
        hydrateState()
        sessionProvider.observeAudioApps { [weak self] newApps in
            Task { @MainActor in
                self?.apps = newApps
                self?.hydrateState()
                self?.refreshOutputDevices()
            }
        }
    }

    public func setGain(for app: AudioApp, gain: Float) {
        useCase.setGain(gain, for: app)
        var current = volumeByBundleID[app.bundleID] ?? VolumeState(bundleID: app.bundleID)
        current.gain = max(0.0, min(gain, 1.0))
        volumeByBundleID[app.bundleID] = current
    }

    public func setMuted(for app: AudioApp, muted: Bool) {
        useCase.setMuted(muted, for: app)
        var current = volumeByBundleID[app.bundleID] ?? VolumeState(bundleID: app.bundleID)
        current.isMuted = muted
        volumeByBundleID[app.bundleID] = current
    }

    public func reset() {
        apps.forEach { app in
            setGain(for: app, gain: 1.0)
            setMuted(for: app, muted: false)
        }
    }

    public func setErrorMessage(_ message: String?) {
        errorMessage = message
    }

    public func setOutputDevice(_ deviceID: String) {
        guard let router else { return }
        do {
            try router.setOutputDevice(deviceID)
            useCase.outputDeviceDidChange()
            refreshOutputDevices()
        } catch {
            errorMessage = "Unable to switch output device."
        }
    }

    private func hydrateState() {
        for app in apps {
            if let saved = settingsStore.loadVolumeState(for: app.bundleID) {
                volumeByBundleID[app.bundleID] = saved
                useCase.applySavedState(to: app)
            } else {
                volumeByBundleID[app.bundleID] = VolumeState(bundleID: app.bundleID)
            }
        }
    }

    private func refreshOutputDevices() {
        guard let router else { return }
        outputDevices = router.availableOutputDevices()
        selectedOutputDeviceID = outputDevices.first(where: { $0.isDefault })?.id
    }
}
