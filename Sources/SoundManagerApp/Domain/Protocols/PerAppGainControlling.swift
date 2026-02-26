import Foundation

public protocol PerAppGainControlling {
    func setGain(_ gain: Float, for bundleID: String)
    func setMuted(_ muted: Bool, for bundleID: String)
    func gainState(for bundleID: String) -> VolumeState?
    func outputDeviceDidChange()
}
