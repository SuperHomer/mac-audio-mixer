import Foundation

@MainActor
final class MenuBarCoordinator: ObservableObject {
    let mixerViewModel: MixerViewModel
    private let audioEngineSupervisor: AudioEngineSupervisor

    init(mixerViewModel: MixerViewModel, audioEngineSupervisor: AudioEngineSupervisor) {
        self.mixerViewModel = mixerViewModel
        self.audioEngineSupervisor = audioEngineSupervisor
    }

    static func buildDefault() -> MenuBarCoordinator {
        let sessionProvider = CoreAudioSessionProvider()
        let gainController = PerAppGainController()
        let settingsStore = UserDefaultsSettingsStore()
        let useCase = MixerUseCase(
            sessionProvider: sessionProvider,
            gainController: gainController,
            settingsStore: settingsStore
        )
        let router = VirtualDeviceRouter()
        let viewModel = MixerViewModel(
            useCase: useCase,
            sessionProvider: sessionProvider,
            settingsStore: settingsStore,
            router: router
        )
        let supervisor = AudioEngineSupervisor(router: router)
        return MenuBarCoordinator(mixerViewModel: viewModel, audioEngineSupervisor: supervisor)
    }

    func start() {
        do {
            try audioEngineSupervisor.start()
            mixerViewModel.start()
        } catch {
            mixerViewModel.setErrorMessage("Unable to start audio routing.")
        }
    }
}
