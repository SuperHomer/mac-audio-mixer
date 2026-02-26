import Foundation
import CoreAudio

@available(macOS 14.2, *)
final class TapMixEngine {
    private let keySubDeviceUID = "uid"
    private let keySubTapUID = "uid"
    private let keySubTapDrift = "drift"
    private let keySubTapDriftQuality = "drift quality"
    private let keyAggregateUID = "uid"
    private let keyAggregateName = "name"
    private let keyAggregatePrivate = "private"
    private let keyAggregateStacked = "stacked"
    private let keyAggregateSubdevices = "subdevices"
    private let keyAggregateTaps = "taps"
    private let keyAggregateTapAutostart = "tapautostart"
    private let keyAggregateMaster = "master"

    private struct TapInfo {
        let bundleID: String
        let tapID: AudioObjectID
        let tapUUID: String
    }

    private let queue = DispatchQueue(label: "com.soundmanager.tap-mix-engine")
    private let snapshotLock = NSLock()
    private var tapByBundleID: [String: TapInfo] = [:]
    private var orderedBundleIDs: [String] = []
    private var gainByBundleID: [String: Float] = [:]
    private var lastNonZeroGainByBundleID: [String: Float] = [:]
    private var snapshotOrderedBundleIDs: [String] = []
    private var snapshotGainByBundleID: [String: Float] = [:]

    private var aggregateDeviceID: AudioObjectID?
    private var ioProcID: AudioDeviceIOProcID?
    private var currentOutputDeviceUID: String?

    func setGain(_ gain: Float, for bundleID: String) {
        queue.async {
            let clamped = max(0.0, min(gain, 1.0))
            let current = self.gainByBundleID[bundleID] ?? 1.0
            if abs(current - clamped) < 0.0001 {
                return
            }
            self.gainByBundleID[bundleID] = clamped
            if clamped > 0.0001 {
                self.lastNonZeroGainByBundleID[bundleID] = clamped
            }
            self.updateMixSnapshotLocked()

            let wasControlled = current < 0.9999
            let isControlled = clamped < 0.9999
            if wasControlled != isControlled || self.aggregateDeviceID == nil || self.ioProcID == nil {
                self.refreshGraphLocked()
            }
        }
    }

    func setMuted(_ muted: Bool, for bundleID: String) {
        queue.async {
            let current = self.gainByBundleID[bundleID] ?? 1.0
            if current > 0.0001 {
                self.lastNonZeroGainByBundleID[bundleID] = current
            }
            let restored = self.lastNonZeroGainByBundleID[bundleID] ?? 1.0
            let newValue = muted ? 0.0 : max(0.0, min(restored, 1.0))
            if abs(current - newValue) < 0.0001 {
                return
            }
            self.gainByBundleID[bundleID] = newValue
            self.updateMixSnapshotLocked()

            let wasControlled = current < 0.9999
            let isControlled = newValue < 0.9999
            if wasControlled != isControlled || self.aggregateDeviceID == nil || self.ioProcID == nil {
                self.refreshGraphLocked()
            }
        }
    }

    func stop() {
        queue.sync {
            teardownAggregateLocked()
            destroyAllTapsLocked()
        }
    }

    func outputDeviceDidChange() {
        queue.async {
            self.refreshGraphLocked()
        }
    }

    private func refreshGraphLocked() {
        let targetBundleIDs = gainByBundleID
            .filter { $0.value < 0.9999 }
            .map(\.key)
            .sorted()

        guard let outputDeviceID = currentDefaultOutputDeviceID(),
              let outputDeviceUID = deviceUID(for: outputDeviceID) else {
            teardownAggregateLocked()
            currentOutputDeviceUID = nil
            return
        }

        let currentBundleIDs = tapByBundleID.keys.sorted()
        let membershipChanged = currentBundleIDs != targetBundleIDs
        let outputChanged = outputDeviceUID != currentOutputDeviceUID
        let needsBuild = aggregateDeviceID == nil || ioProcID == nil
        let needsRebuild = membershipChanged || outputChanged || needsBuild

        if targetBundleIDs.isEmpty {
            teardownAggregateLocked()
            _ = syncTapsLocked(for: [])
            return
        }

        guard needsRebuild else { return }

        // Prevent HAL instability by never mutating tap membership on a live aggregate.
        teardownAggregateLocked()
        _ = syncTapsLocked(for: targetBundleIDs)

        if tapByBundleID.isEmpty {
            currentOutputDeviceUID = nil
            return
        }

        rebuildAggregateLocked(outputDeviceUID: outputDeviceUID)
    }

    private func syncTapsLocked(for bundleIDs: [String]) -> Bool {
        var changed = false
        let keep = Set(bundleIDs)

        for (bundleID, tapInfo) in tapByBundleID where !keep.contains(bundleID) {
            _ = AudioHardwareDestroyProcessTap(tapInfo.tapID)
            tapByBundleID.removeValue(forKey: bundleID)
            changed = true
        }

        for bundleID in bundleIDs where tapByBundleID[bundleID] == nil {
            guard let processObjectIDs = lookupRunningProcessObjectIDs(for: bundleID), !processObjectIDs.isEmpty else {
                continue
            }

            let tapDescription = CATapDescription(stereoMixdownOfProcesses: processObjectIDs)
            tapDescription.name = "SoundManager Mix \(bundleID)"
            tapDescription.isPrivate = true
            // Keep the source app muted while the tap is active.
            tapDescription.muteBehavior = CATapMuteBehavior(rawValue: 1) ?? .init(rawValue: 1)!

            var tapID: AudioObjectID = 0
            guard AudioHardwareCreateProcessTap(tapDescription, &tapID) == noErr else {
                continue
            }

            let tapUUID = tapDescription.uuid.uuidString
            tapByBundleID[bundleID] = TapInfo(bundleID: bundleID, tapID: tapID, tapUUID: tapUUID)
            changed = true
        }

        let newOrderedBundleIDs = tapByBundleID.keys.sorted()
        if newOrderedBundleIDs != orderedBundleIDs {
            orderedBundleIDs = newOrderedBundleIDs
            changed = true
        }

        updateMixSnapshotLocked()

        return changed
    }

    private func rebuildAggregateLocked(outputDeviceUID: String) {
        teardownAggregateLocked()

        let subDeviceList: [[String: Any]] = [
            [
                keySubDeviceUID: outputDeviceUID,
                keySubTapDrift: false
            ]
        ]

        let tapList: [[String: Any]] = orderedBundleIDs.compactMap { bundleID in
            guard let tapInfo = tapByBundleID[bundleID] else { return nil }
            return [
                keySubTapUID: tapInfo.tapUUID,
                keySubTapDrift: false,
                keySubTapDriftQuality: Int(kAudioAggregateDriftCompensationLowQuality)
            ]
        }

        guard !tapList.isEmpty else { return }

        let aggregateUID = "com.soundmanager.aggregate.\(UUID().uuidString)"
        let composition: [String: Any] = [
            keyAggregateUID: aggregateUID,
            keyAggregateName: "SoundManager Tap Mix",
            keyAggregatePrivate: true,
            keyAggregateStacked: false,
            keyAggregateSubdevices: subDeviceList,
            keyAggregateTaps: tapList,
            keyAggregateTapAutostart: true,
            keyAggregateMaster: outputDeviceUID
        ]

        var newAggregateID: AudioObjectID = 0
        guard AudioHardwareCreateAggregateDevice(composition as CFDictionary, &newAggregateID) == noErr else {
            return
        }

        aggregateDeviceID = newAggregateID

        var createdIOProcID: AudioDeviceIOProcID?
        let status = AudioDeviceCreateIOProcIDWithBlock(&createdIOProcID, newAggregateID, nil) { [weak self] _, inInputData, _, outOutputData, _ in
            self?.mix(inInputData: inInputData, outOutputData: outOutputData)
        }
        guard status == noErr, let createdIOProcID else {
            teardownAggregateLocked()
            return
        }

        ioProcID = createdIOProcID
        guard AudioDeviceStart(newAggregateID, createdIOProcID) == noErr else {
            teardownAggregateLocked()
            return
        }
        currentOutputDeviceUID = outputDeviceUID
    }

    private func mix(inInputData: UnsafePointer<AudioBufferList>?, outOutputData: UnsafeMutablePointer<AudioBufferList>?) {
        guard let inInputData, let outOutputData else { return }

        let snapshot = mixSnapshot()
        let orderedBundles = snapshot.0
        let gains = snapshot.1

        let inputBuffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inInputData))
        let outputBuffers = UnsafeMutableAudioBufferListPointer(outOutputData)

        guard !outputBuffers.isEmpty else { return }

        for outputBufferIndex in 0..<outputBuffers.count {
            guard let outData = outputBuffers[outputBufferIndex].mData else { continue }
            memset(outData, 0, Int(outputBuffers[outputBufferIndex].mDataByteSize))
        }

        if orderedBundles.isEmpty || inputBuffers.isEmpty {
            return
        }

        let outputChannelCount = outputBuffers.count
        for tapIndex in 0..<orderedBundles.count {
            let bundleID = orderedBundles[tapIndex]
            let gain = gains[bundleID] ?? 1.0
            if gain <= 0.0001 { continue }

            for channelIndex in 0..<outputChannelCount {
                let inputBufferIndex = (tapIndex * outputChannelCount) + channelIndex
                guard inputBufferIndex < inputBuffers.count else { continue }
                guard let inData = inputBuffers[inputBufferIndex].mData,
                      let outData = outputBuffers[channelIndex].mData else { continue }

                let byteCount = min(
                    Int(inputBuffers[inputBufferIndex].mDataByteSize),
                    Int(outputBuffers[channelIndex].mDataByteSize)
                )
                mixFloatBufferAdd(
                    inData: inData,
                    outData: outData,
                    byteCount: byteCount,
                    gain: gain
                )
            }
        }
    }

    private func mixFloatBufferAdd(
        inData: UnsafeMutableRawPointer,
        outData: UnsafeMutableRawPointer,
        byteCount: Int,
        gain: Float
    ) {
        guard byteCount >= MemoryLayout<Float>.size else { return }

        let sampleCount = byteCount / MemoryLayout<Float>.size
        let inSamples = inData.bindMemory(to: Float.self, capacity: sampleCount)
        let outSamples = outData.bindMemory(to: Float.self, capacity: sampleCount)
        for index in 0..<sampleCount {
            let mixed = outSamples[index] + (inSamples[index] * gain)
            outSamples[index] = max(-1.0, min(1.0, mixed))
        }
    }

    private func teardownAggregateLocked() {
        if let aggregateDeviceID, let ioProcID {
            _ = AudioDeviceStop(aggregateDeviceID, ioProcID)
            _ = AudioDeviceDestroyIOProcID(aggregateDeviceID, ioProcID)
            self.ioProcID = nil
        }

        if let aggregateDeviceID {
            _ = AudioHardwareDestroyAggregateDevice(aggregateDeviceID)
            self.aggregateDeviceID = nil
        }
        currentOutputDeviceUID = nil
    }

    private func destroyAllTapsLocked() {
        for (_, tapInfo) in tapByBundleID {
            _ = AudioHardwareDestroyProcessTap(tapInfo.tapID)
        }
        tapByBundleID.removeAll()
        orderedBundleIDs.removeAll()
        updateMixSnapshotLocked()
    }

    private func updateMixSnapshotLocked() {
        snapshotLock.lock()
        snapshotOrderedBundleIDs = orderedBundleIDs
        snapshotGainByBundleID = gainByBundleID
        snapshotLock.unlock()
    }

    private func mixSnapshot() -> ([String], [String: Float]) {
        snapshotLock.lock()
        let ordered = snapshotOrderedBundleIDs
        let gains = snapshotGainByBundleID
        snapshotLock.unlock()
        return (ordered, gains)
    }

    private func lookupRunningProcessObjectIDs(for bundleID: String) -> [AudioObjectID]? {
        guard let processObjectIDs = getProcessObjectIDs() else { return nil }
        return processObjectIDs.filter { objectID in
            guard getIsRunningOutput(for: objectID),
                  let processBundleID = getBundleID(for: objectID) else {
                return false
            }
            return canonicalBundleID(from: processBundleID) == bundleID
        }
    }

    private func canonicalBundleID(from bundleID: String) -> String {
        let helperSuffix = ".helper"
        guard bundleID.lowercased().hasSuffix(helperSuffix) else { return bundleID }

        let parentEndIndex = bundleID.index(bundleID.endIndex, offsetBy: -helperSuffix.count)
        let candidateParent = String(bundleID[..<parentEndIndex])
        guard !candidateParent.isEmpty else { return bundleID }
        return candidateParent
    }

    private func getProcessObjectIDs() -> [AudioObjectID]? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize
        ) == noErr,
        dataSize > 0 else {
            return nil
        }

        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        var processObjectIDs = [AudioObjectID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize,
            &processObjectIDs
        ) == noErr else {
            return nil
        }

        return processObjectIDs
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

    private func currentDefaultOutputDeviceID() -> AudioObjectID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID = AudioObjectID(0)
        var dataSize = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize,
            &deviceID
        ) == noErr else {
            return nil
        }
        return deviceID
    }

    private func deviceUID(for deviceID: AudioObjectID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceUID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var unmanagedCFString: Unmanaged<CFString>?
        var dataSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(
            deviceID,
            &address,
            0,
            nil,
            &dataSize,
            &unmanagedCFString
        ) == noErr,
        let unmanagedCFString else {
            return nil
        }

        return unmanagedCFString.takeRetainedValue() as String
    }
}
