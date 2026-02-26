import SwiftUI

struct MenuBarView: View {
    @ObservedObject var viewModel: MixerViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            outputDeviceSection

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
                    .font(.caption)
            }

            if viewModel.apps.isEmpty {
                Text("No active audio apps")
                    .foregroundStyle(.secondary)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(viewModel.apps) { app in
                            AppRowView(
                                app: app,
                                volumeState: viewModel.volumeByBundleID[app.bundleID] ?? VolumeState(bundleID: app.bundleID),
                                onGainChanged: { viewModel.setGain(for: app, gain: $0) },
                                onMutedChanged: { viewModel.setMuted(for: app, muted: $0) }
                            )
                        }
                    }
                }
            }

            HStack {
                Spacer()
                Button("Reset") {
                    viewModel.reset()
                }
            }
        }
        .padding(12)
    }

    private var header: some View {
        HStack {
            Text("Per-App Mixer")
                .font(.headline)
            Spacer()
        }
    }

    @ViewBuilder
    private var outputDeviceSection: some View {
        if !viewModel.outputDevices.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Output Device")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Picker(
                    "Output Device",
                    selection: Binding(
                        get: { viewModel.selectedOutputDeviceID ?? "" },
                        set: { viewModel.setOutputDevice($0) }
                    )
                ) {
                    ForEach(viewModel.outputDevices) { device in
                        Text(device.name).tag(device.id)
                    }
                }
                .pickerStyle(.menu)
            }
        }
    }
}
