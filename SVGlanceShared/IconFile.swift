import AppKit

/// Packs a drawing's icon in Apple's icon format, with only the sizes Finder needs.
enum IconFile {
    static func data(for artwork: SVGArtwork) -> Data? {
        var body = Data()
        // 16 and 32 points at double size, and 256 points at double size. macOS scales these for everything in between.
        for (kind, pixels) in [("ic11", 32), ("ic12", 64), ("ic14", 512)] {
            guard let bitmap = IconTile.bitmap(artwork, pixels: pixels),
                  let png = NSBitmapImageRep(cgImage: bitmap).representation(using: .png, properties: [:])
            else { return nil }
            body += Data(kind.utf8) + bytes(png.count + 8) + png
        }
        return Data("icns".utf8) + bytes(body.count + 8) + body
    }

    /// The resource fork that holds the icon. This is where macOS looks for a file's own icon.
    static func resourceFork(with icon: Data) -> Data {
        let content = bytes(icon.count) + icon
        // One resource: kind "icns", number -16455, right at the start of the content.
        let map = Data(count: 24) + Data([0, 28, 0, 50, 0, 0]) + Data("icns".utf8) + Data([0, 0, 0, 10])
            + Data([0xBF, 0xB9, 0xFF, 0xFF]) + Data(count: 8)
        return bytes(256) + bytes(256 + content.count) + bytes(content.count) + bytes(map.count) + Data(count: 240) + content + map
    }

    private static func bytes(_ number: Int) -> Data { withUnsafeBytes(of: UInt32(number).bigEndian) { Data($0) } }
}
