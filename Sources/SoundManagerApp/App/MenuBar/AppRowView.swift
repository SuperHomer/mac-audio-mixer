import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct AppRowView: View {
    let app: AudioApp
    let volumeState: VolumeState
    let onGainChanged: (Float) -> Void
    let onMutedChanged: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(nsImage: appIcon)
                    .resizable()
                    .frame(width: 16, height: 16)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                Text(app.displayName)
                    .font(.subheadline)
                Spacer()
                Toggle("Mute", isOn: Binding(
                    get: { volumeState.isMuted },
                    set: { onMutedChanged($0) }
                ))
                .labelsHidden()
            }

            Slider(
                value: Binding(
                    get: { Double(volumeState.gain) },
                    set: { onGainChanged(Float($0)) }
                ),
                in: 0...1
            )
        }
        .padding(.vertical, 4)
    }

    private var appIcon: NSImage {
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) {
            return NSWorkspace.shared.icon(forFile: appURL.path)
        }
        if let icon = NSRunningApplication(processIdentifier: app.processID)?.icon {
            return icon
        }
        return NSWorkspace.shared.icon(for: .application)
    }
}
