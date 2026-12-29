import Foundation
import UIKit

/// The member's own picture. It stays on this phone and is never sent to the server.
struct Photo: Codable {
    var owner: String
    var jpeg: Data

    private static var file: URL? {
        try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("photo.json")
    }

    /// Only the picture of the person who is signed in now.
    static func load(for owner: String) -> Data? {
        guard let file, let data = try? Data(contentsOf: file), let photo = try? JSONDecoder().decode(Photo.self, from: data) else { return nil }
        return photo.owner == owner ? photo.jpeg : nil
    }

    func save() {
        guard let file = Photo.file, let data = try? JSONEncoder().encode(self) else { return }
        #if os(iOS)
        try? data.write(to: file, options: [.atomic, .completeFileProtection])
        #else
        try? data.write(to: file, options: .atomic)
        #endif
    }

    static func delete() {
        if let file { try? FileManager.default.removeItem(at: file) }
    }

    /// Cuts the middle square out of a picture and makes it small.
    static func square(_ picture: Data, side: CGFloat = 384) -> Data? {
        guard let image = UIImage(data: picture), image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = side / min(image.size.width, image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).jpegData(withCompressionQuality: 0.85) { _ in
            image.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height))
        }
    }
}
