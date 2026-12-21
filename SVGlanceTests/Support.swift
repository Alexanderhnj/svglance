import AppKit
import Testing

/// A folder that is thrown away again after the test.
final class TemporaryFolder {
    let url: URL

    init() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("svglance-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        url = URL(fileURLWithPath: Places.realPath(folder.path), isDirectory: true)
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    @discardableResult
    func write(_ name: String, _ text: String = Drawing.whiteStar) throws -> URL {
        let file = url.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
        return file
    }
}

enum Drawing {
    static func svg(_ body: String, size: String = #"width="64" height="64" viewBox="0 0 64 64""#) -> String {
        #"<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" \#(size)>\#(body)</svg>"#
    }

    static let whiteStar = svg(#"<path d="M32 6l8 18 20 2-15 13 4 19-17-10-17 10 4-19L4 26l20-2z" fill="white"/>"#)
    static let blackSquare = svg(#"<rect x="8" y="8" width="48" height="48" fill="black"/>"#)

    static func load(_ text: String) throws -> SVGArtwork { try SVGArtwork(data: Data(text.utf8)) }
}

struct Pixel: Equatable { var red = 0, green = 0, blue = 0, alpha = 0 }

/// The colour at a place given from the top left, as a fraction of the picture.
func pixel(_ image: CGImage, x: Double, y: Double) -> Pixel {
    let context = CGContext.bitmap(width: image.width, height: image.height)!
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let column = min(image.width - 1, Int(x * Double(image.width))), row = min(image.height - 1, Int(y * Double(image.height)))
    let bytes = context.data!.assumingMemoryBound(to: UInt8.self) + row * context.bytesPerRow + column * 4
    return Pixel(red: Int(bytes[0]), green: Int(bytes[1]), blue: Int(bytes[2]), alpha: Int(bytes[3]))
}
