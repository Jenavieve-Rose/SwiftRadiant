// SPDX-License-Identifier: GPL-2.0-or-later
import CoreGraphics
import Foundation
import RadiantFoundation
import RadiantGames

/// A small picture of a texture, or the reason why there is none.
enum TextureThumbnail: Sendable {
    /// The picture, and the texture's own width and height in pixels.
    case picture(CGImage, width: Int, height: Int)

    /// Why there is none, in a sentence.
    case problem(String)

    /// The longest side of the picture in pixels: enough for a screen with two pixels in a point.
    static let size = 128
}

extension GameAssets {
    /// Makes a small picture of a texture, away from the main actor.
    ///
    /// - Parameter name: The texture's name.
    /// - Returns: The picture, or why there is none.
    @concurrent
    func thumbnail(of name: String) async -> TextureThumbnail {
        guard let library else { return .problem("The game’s palette is missing.") }
        do {
            guard let texture = try library.texture(named: name) else {
                return .problem(
                    library.names.contains(name)
                        ? "Its shader has no picture the game’s files hold." : "The game has no such texture.")
            }
            guard let image = CGImage.make(from: texture.image) else { return .problem("Its picture is empty.") }
            return .picture(Self.shrunk(image), width: texture.width, height: texture.height)
        } catch {
            return .problem("Its file is damaged: \(error.reason).")
        }
    }

    /// Returns a picture no larger than a thumbnail.
    ///
    /// - Parameter image: The picture.
    /// - Returns: A smaller one, or the picture itself when it is small.
    private static func shrunk(_ image: CGImage) -> CGImage {
        let longest = max(image.width, image.height)
        guard longest > TextureThumbnail.size, let space = image.colorSpace else { return image }
        let scale = Double(TextureThumbnail.size) / Double(longest)
        let size = CGSize(
            width: max(1, (Double(image.width) * scale).rounded()),
            height: max(1, (Double(image.height) * scale).rounded()))
        // The context makes and keeps its own memory, as it is given none.
        guard
            let context = unsafe CGContext(
                data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return image }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(origin: .zero, size: size))
        return context.makeImage() ?? image
    }
}

/// The small pictures that were made, which macOS may take back when memory is short.
@MainActor
final class ThumbnailMemory<Thumbnail> {
    /// A picture that the cache can hold.
    private final class Entry {
        /// The picture.
        let thumbnail: Thumbnail

        /// Creates an entry.
        ///
        /// - Parameter thumbnail: The picture.
        init(_ thumbnail: Thumbnail) { self.thumbnail = thumbnail }
    }

    /// The pictures by name.
    private let cache = NSCache<NSString, Entry>()

    /// The picture of something, or `nil` when it has to be made.
    ///
    /// - Parameter name: Its name.
    subscript(name: String) -> Thumbnail? {
        get { cache.object(forKey: name as NSString)?.thumbnail }
        set { if let newValue { cache.setObject(Entry(newValue), forKey: name as NSString) } }
    }
}
