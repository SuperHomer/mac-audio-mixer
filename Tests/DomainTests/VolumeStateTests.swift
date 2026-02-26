import Testing
@testable import SoundManagerApp

struct VolumeStateTests {
    @Test
    func initializerClampsGain() {
        let high = VolumeState(bundleID: "com.test.app", gain: 3.0, isMuted: false)
        let low = VolumeState(bundleID: "com.test.app", gain: -2.0, isMuted: false)

        #expect(high.gain == 1.0)
        #expect(low.gain == 0.0)
    }
}
