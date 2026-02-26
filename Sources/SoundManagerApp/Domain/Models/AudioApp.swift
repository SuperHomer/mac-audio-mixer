import Foundation

public struct AudioApp: Identifiable, Hashable, Sendable {
    public let bundleID: String
    public let processID: Int32
    public let displayName: String
    public var isActiveAudioSource: Bool

    public var id: String { bundleID + ":" + String(processID) }

    public init(
        bundleID: String,
        processID: Int32,
        displayName: String,
        isActiveAudioSource: Bool
    ) {
        self.bundleID = bundleID
        self.processID = processID
        self.displayName = displayName
        self.isActiveAudioSource = isActiveAudioSource
    }
}
