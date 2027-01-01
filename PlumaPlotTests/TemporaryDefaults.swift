import SwiftUI

/// Preferences that are never written to a file, and are gone with the test.
final class TemporaryDefaults: UserDefaults {
    private var values: [String: Any] = [:]

    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func object(forKey key: String) -> Any? { values[key] }
    override func array(forKey key: String) -> [Any]? { values[key] as? [Any] }
    override func dictionary(forKey key: String) -> [String: Any]? { values[key] as? [String: Any] }
}

extension View {
    /// Whatever is turned on in the app doesn't change the test.
    func withDefaultSettings() -> some View {
        defaultAppStorage(UserDefaults(suiteName: "PlumaPlotTests")!)
    }
}
