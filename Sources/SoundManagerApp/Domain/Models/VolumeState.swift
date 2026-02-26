import Foundation

public struct VolumeState: Codable, Equatable, Sendable {
    public let bundleID: String
    public var gain: Float
    public var isMuted: Bool

    public init(bundleID: String, gain: Float = 1.0, isMuted: Bool = false) {
        self.bundleID = bundleID
        self.gain = max(0.0, min(gain, 1.0))
        self.isMuted = isMuted
    }
}
