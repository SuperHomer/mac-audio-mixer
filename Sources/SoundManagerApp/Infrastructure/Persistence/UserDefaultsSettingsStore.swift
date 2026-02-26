import Foundation

public final class UserDefaultsSettingsStore: SettingsStoring {
    private let userDefaults: UserDefaults
    private let storageKey = "volume_states"

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    public func loadVolumeState(for bundleID: String) -> VolumeState? {
        allVolumeStates().first(where: { $0.bundleID == bundleID })
    }

    public func saveVolumeState(_ state: VolumeState) {
        var states = allVolumeStates().filter { $0.bundleID != state.bundleID }
        states.append(state)
        guard let data = try? JSONEncoder().encode(states) else { return }
        userDefaults.set(data, forKey: storageKey)
    }

    public func allVolumeStates() -> [VolumeState] {
        guard let data = userDefaults.data(forKey: storageKey) else { return [] }
        return (try? JSONDecoder().decode([VolumeState].self, from: data)) ?? []
    }
}
