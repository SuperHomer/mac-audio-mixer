import Foundation
import Testing
@testable import SoundManagerApp

@MainActor
struct MixerViewModelTests {
    @Test
    func setGainUpdatesInMemoryState() {
        let session = MockSessionProvider(apps: [
            AudioApp(bundleID: "com.apple.Safari", processID: 100, displayName: "Safari", isActiveAudioSource: true)
        ])
        let gain = PerAppGainController()
        let store = UserDefaultsSettingsStore(userDefaults: UserDefaults(suiteName: "MixerViewModelTests")!)
        let useCase = MixerUseCase(sessionProvider: session, gainController: gain, settingsStore: store)
        let viewModel = MixerViewModel(useCase: useCase, sessionProvider: session, settingsStore: store)

        viewModel.start()
        let app = viewModel.apps[0]
        viewModel.setGain(for: app, gain: 0.25)

        #expect(viewModel.volumeByBundleID[app.bundleID]?.gain == 0.25)
    }
}

private final class MockSessionProvider: AudioSessionProviding {
    private let apps: [AudioApp]

    init(apps: [AudioApp]) {
        self.apps = apps
    }

    func currentAudioApps() -> [AudioApp] {
        apps
    }

    func observeAudioApps(_ onChange: @escaping @Sendable ([AudioApp]) -> Void) {
        onChange(apps)
    }
}
