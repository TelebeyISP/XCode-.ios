import UIKit

/// The AUTHENTIC app, which people sign in with.
@MainActor enum AuthenticApp {
    /// Works because Info.plist lists `authentic` under LSApplicationQueriesSchemes.
    static var isInstalled: Bool {
        guard let url = URL(string: "authentic://login") else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    /// False when nothing opened. Follows only AUTHENTIC's own link or a secure one that an app handles, whatever the server sends.
    static func open(_ link: String) async -> Bool {
        guard let url = URL(string: link) else { return false }
        switch url.scheme {
        case "authentic": return await UIApplication.shared.open(url)
        case "https": return await UIApplication.shared.open(url, options: [.universalLinksOnly: true])
        default: return false
        }
    }
}
