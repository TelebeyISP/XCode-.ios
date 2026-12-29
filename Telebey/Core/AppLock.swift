import Foundation
import LocalAuthentication

/// Face ID, Touch ID or the phone's passcode before the account shows.
enum AppLock {
    static let setting = "lockWithFaceID"
    static var isOn: Bool { UserDefaults.standard.bool(forKey: setting) }
    /// Short trips to another app, such as a bank's, don't lock it.
    static let grace: TimeInterval = 120

    @MainActor static func unlock() async -> Bool {
        (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: L("Show your account"))) ?? false
    }
}
