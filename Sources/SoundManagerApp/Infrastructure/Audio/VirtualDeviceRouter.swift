import Foundation
import CoreAudio

public enum RouterError: Error {
    case deviceNotFound
    case unableToSetDefaultOutput
}

public final class VirtualDeviceRouter: DeviceRoutingControlling {
    private(set) var isRouting = false

    public init() {}

    public func startRouting() throws {
        isRouting = true
    }

    public func stopRouting() {
        isRouting = false
    }

    public func availableOutputDevices() -> [OutputDevice] {
        guard let deviceIDs = getAllDeviceIDs() else { return [] }
        let defaultID = getDefaultOutputDeviceID()

        return deviceIDs.compactMap { deviceID in
            guard isOutputCapable(deviceID) else { return nil }
            return OutputDevice(
                id: String(deviceID),
                name: getDeviceName(deviceID) ?? "Audio Device \(deviceID)",
                isDefault: defaultID == deviceID
            )
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public func setOutputDevice(_ deviceID: String) throws {
        guard let numericID = UInt32(deviceID),
              availableOutputDevices().contains(where: { $0.id == deviceID }) else {
            throw RouterError.deviceNotFound
        }
        let objectID = AudioObjectID(numericID)

        try setDefaultOutputDevice(objectID)
    }

    private func getAllDeviceIDs() -> [AudioObjectID]? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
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
        ) == noErr, dataSize > 0 else {
            return nil
        }

        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        var devices = [AudioObjectID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize,
            &devices
        ) == noErr else {
            return nil
        }

        return devices
    }

    private func getDefaultOutputDeviceID() -> AudioObjectID? {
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

    private func setDefaultOutputDevice(_ deviceID: AudioObjectID) throws {
        var target = deviceID
        let dataSize = UInt32(MemoryLayout<AudioObjectID>.size)

        var outputAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let outputStatus = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &outputAddress,
            0,
            nil,
            dataSize,
            &target
        )
        guard outputStatus == noErr else {
            throw RouterError.unableToSetDefaultOutput
        }

        var systemAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &systemAddress,
            0,
            nil,
            dataSize,
            &target
        )
    }

    private func isOutputCapable(_ deviceID: AudioObjectID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &dataSize) == noErr,
              dataSize >= UInt32(MemoryLayout<AudioBufferList>.size) else {
            return false
        }

        let listPointer = UnsafeMutableRawPointer.allocate(
            byteCount: Int(dataSize),
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { listPointer.deallocate() }

        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, listPointer) == noErr else {
            return false
        }

        let bufferList = listPointer.assumingMemoryBound(to: AudioBufferList.self)
        let count = Int(bufferList.pointee.mNumberBuffers)
        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        guard count == buffers.count else { return false }

        return buffers.contains(where: { $0.mNumberChannels > 0 })
    }

    private func getDeviceName(_ deviceID: AudioObjectID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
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
