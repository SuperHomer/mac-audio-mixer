import Foundation

public protocol SettingsStoring {
    func loadVolumeState(for bundleID: String) -> VolumeState?
    func saveVolumeState(_ state: VolumeState)
    func allVolumeStates() -> [VolumeState]
}
