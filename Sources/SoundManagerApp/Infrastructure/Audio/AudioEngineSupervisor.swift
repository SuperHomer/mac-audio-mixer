import Foundation

public final class AudioEngineSupervisor {
    private let router: any DeviceRoutingControlling

    public init(router: any DeviceRoutingControlling) {
        self.router = router
    }

    public func start() throws {
        try router.startRouting()
    }

    public func stop() {
        router.stopRouting()
    }
}
