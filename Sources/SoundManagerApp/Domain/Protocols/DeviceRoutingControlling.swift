import Foundation

public protocol DeviceRoutingControlling {
    func startRouting() throws
    func stopRouting()
    func availableOutputDevices() -> [OutputDevice]
    func setOutputDevice(_ deviceID: String) throws
}
