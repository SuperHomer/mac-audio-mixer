import Foundation
import AppKit
import CoreAudio

public final class CoreAudioSessionProvider: AudioSessionProviding {
    private var observer: (@Sendable ([AudioApp]) -> Void)?
    private var pollTimer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "com.soundmanager.audio-session-provider")

    public init() {}

    public func currentAudioApps() -> [AudioApp] {
        loadActiveOutputApps()
    }

    public func observeAudioApps(_ onChange: @escaping @Sendable ([AudioApp]) -> Void) {
        observer = onChange
        onChange(loadActiveOutputApps())
        startPollingIfNeeded()
    }

    // Test/debug hook for injecting updates before wiring real Core Audio callbacks.
    public func emitMockUpdate(_ apps: [AudioApp]) {
        observer?(apps)
    }

    deinit {
        pollTimer?.cancel()
    }

    private func startPollingIfNeeded() {
        guard pollTimer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1, repeating: 1.5)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let apps = self.loadActiveOutputApps()
            self.observer?(apps)
        }
        pollTimer = timer
        timer.resume()
    }

    private func loadActiveOutputApps() -> [AudioApp] {
        guard let processObjectIDs = getProcessObjectIDs() else { return [] }

        var apps: [AudioApp] = []
        apps.reserveCapacity(processObjectIDs.count)

        for objectID in processObjectIDs {
            guard let pid = getPID(for: objectID), pid > 0 else { continue }
            guard getIsRunningOutput(for: objectID) else { continue }
            guard let rawBundleID = getBundleID(for: objectID), !rawBundleID.isEmpty else { continue }

            let bundleID = canonicalBundleID(from: rawBundleID)
            let displayName = displayName(for: bundleID, pid: pid, fallback: rawBundleID)
            apps.append(
                AudioApp(
                    bundleID: bundleID,
                    processID: pid,
                    displayName: displayName,
                    isActiveAudioSource: true
                )
            )
        }

        return apps
            .reduce(into: [String: AudioApp]()) { result, app in
                result[app.bundleID] = app
            }
            .values
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    private func canonicalBundleID(from bundleID: String) -> String {
        let helperSuffix = ".helper"
        guard bundleID.lowercased().hasSuffix(helperSuffix) else { return bundleID }

        let parentEndIndex = bundleID.index(bundleID.endIndex, offsetBy: -helperSuffix.count)
        let candidateParent = String(bundleID[..<parentEndIndex])
        guard !candidateParent.isEmpty else { return bundleID }
        guard NSWorkspace.shared.urlForApplication(withBundleIdentifier: candidateParent) != nil else { return bundleID }
        return candidateParent
    }

    private func displayName(for bundleID: String, pid: pid_t, fallback: String) -> String {
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID),
           let bundle = Bundle(url: appURL) {
            if let display = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, !display.isEmpty {
                return display
            }
            if let name = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String, !name.isEmpty {
                return name
            }
        }

        if let runningName = NSRunningApplication(processIdentifier: pid)?.localizedName, !runningName.isEmpty {
            return runningName
        }
        return fallback
    }

    private func getProcessObjectIDs() -> [AudioObjectID]? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        let sizeStatus = AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize
        )
        guard sizeStatus == noErr, dataSize > 0 else { return nil }

        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        var objectIDs = [AudioObjectID](repeating: 0, count: count)
        let dataStatus = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize,
            &objectIDs
        )
        guard dataStatus == noErr else { return nil }
        return objectIDs
    }

    private func getPID(for objectID: AudioObjectID) -> pid_t? {
        var pid: pid_t = 0
        var dataSize = UInt32(MemoryLayout<pid_t>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyPID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let status = AudioObjectGetPropertyData(objectID, &address, 0, nil, &dataSize, &pid)
        return status == noErr ? pid : nil
    }

    private func getBundleID(for objectID: AudioObjectID) -> String? {
        var unmanagedCFString: Unmanaged<CFString>?
        var dataSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyBundleID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let status = AudioObjectGetPropertyData(
            objectID,
            &address,
            0,
            nil,
            &dataSize,
            &unmanagedCFString
        )
        guard status == noErr, let unmanagedCFString else { return nil }
        return unmanagedCFString.takeRetainedValue() as String
    }

    private func getIsRunningOutput(for objectID: AudioObjectID) -> Bool {
        var value: UInt32 = 0
        var dataSize = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyIsRunningOutput,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let status = AudioObjectGetPropertyData(objectID, &address, 0, nil, &dataSize, &value)
        return status == noErr && value == 1
    }
}
