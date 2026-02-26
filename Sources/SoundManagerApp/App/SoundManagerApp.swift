import SwiftUI

@main
struct SoundManagerApp: App {
    @StateObject private var coordinator = MenuBarCoordinator.buildDefault()

    var body: some Scene {
        MenuBarExtra("Sound Manager", systemImage: "speaker.wave.2.fill") {
            MenuBarView(viewModel: coordinator.mixerViewModel)
                .frame(minWidth: 360, minHeight: 320)
                .onAppear {
                    coordinator.start()
                }
        }
        .menuBarExtraStyle(.window)
    }
}
