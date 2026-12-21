import AppKit
import UniformTypeIdentifiers

/// The sizes offered when saving a PNG.
enum PNGSize: CaseIterable {
    case original, double, quadruple, px512, px1024, px2048

    /// The longest side of the picture, in pixels.
    func longestSide(for size: CGSize) -> CGFloat {
        let side = max(size.width, size.height)
        let wanted: CGFloat = switch self {
        case .original: side
        case .double: side * 2
        case .quadruple: side * 4
        case .px512: 512
        case .px1024: 1024
        case .px2048: 2048
        }
        return min(max(1, wanted.rounded()), 16_384)
    }

    func title(for size: CGSize) -> String {
        let scale = longestSide(for: size) / max(size.width, size.height)
        let pixels = "\(max(1, Int((size.width * scale).rounded()))) × \(max(1, Int((size.height * scale).rounded()))) px"
        return switch self {
        case .original: "Original, \(pixels)"
        case .double: "2x, \(pixels)"
        case .quadruple: "4x, \(pixels)"
        default: pixels
        }
    }
}

extension SVGArtwork {
    func pngData(longestSide: CGFloat, quarterTurns: Int) -> Data? {
        bitmap(longestSide: longestSide, quarterTurns: quarterTurns)
            .flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
    }
}
