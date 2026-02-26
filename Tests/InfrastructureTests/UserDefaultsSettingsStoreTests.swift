import Foundation
import Testing
@testable import SoundManagerApp

struct UserDefaultsSettingsStoreTests {
    @Test
    func savesAndLoadsVolumeState() {
        let suiteName = "UserDefaultsSettingsStoreTests"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)

        let store = UserDefaultsSettingsStore(userDefaults: defaults)
        let state = VolumeState(bundleID: "com.apple.FaceTime", gain: 0.3, isMuted: false)
        store.saveVolumeState(state)

        let loaded = store.loadVolumeState(for: "com.apple.FaceTime")
        #expect(loaded == state)
    }
}
