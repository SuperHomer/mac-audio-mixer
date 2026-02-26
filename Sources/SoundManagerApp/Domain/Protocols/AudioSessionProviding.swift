import Foundation

public protocol AudioSessionProviding {
    func currentAudioApps() -> [AudioApp]
    func observeAudioApps(_ onChange: @escaping @Sendable ([AudioApp]) -> Void)
}
