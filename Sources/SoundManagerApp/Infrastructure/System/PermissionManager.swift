import Foundation

public enum PermissionState: String {
    case unknown
    case granted
    case denied
}

public final class PermissionManager {
    public init() {}

    public func audioPermissionState() -> PermissionState {
        .unknown
    }
}
