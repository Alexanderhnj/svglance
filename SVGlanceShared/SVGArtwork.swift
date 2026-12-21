import AppKit

/// Why a file cannot be drawn, in words for the person looking at it.
enum SVGProblem: Error, Equatable {
    case missing
    case noAccess
    case tooBig(bytes: Int, limit: Int)
    case empty
    case broken(line: Int?)

    var title: String {
        switch self {
        case .missing: "This file is gone"
        case .noAccess: "SVGlance can’t read this file"
        case .tooBig: "This SVG is too big"
        case .empty: "This SVG is empty"
        case .broken: "This SVG is not complete"
        }
    }

    var detail: String {
        switch self {
        case .missing:
            return "It was moved or deleted."
        case .noAccess:
            return "You can allow it in System Settings, under Privacy & Security, Files & Folders."
        case .tooBig(let bytes, let limit):
            let style = ByteCountFormatStyle(style: .file)
            return "It is \(style.format(Int64(bytes))). SVGlance opens files up to \(style.format(Int64(limit)))."
        case .empty:
            return "There is nothing to draw in it yet."
        case .broken(let line?):
            return "Line \(line) has a mistake, so it can’t be drawn. Open it in a text editor to fix it."
        case .broken(nil):
            return "It has a mistake in it, so it can’t be drawn."
        }
    }
}

/// A drawing that is ready to be rendered at any size.
///
/// The system's own SVG renderer does the work. It never runs scripts, never fetches linked files or web
/// addresses, and does not expand external entities, so the file is used exactly as it is. `SVGSafetyTests`
/// keeps that promise honest.
final class SVGArtwork: @unchecked Sendable {
    /// Files up to this size open in the viewer.
    static let viewerLimit = 50_000_000
    /// Finder icons and Quick Look stay with smaller files, because they run in the background.
    static let iconLimit = 10_000_000

    let size: CGSize
    let byteCount: Int
    private let image: NSImage
    private let lock = NSLock()
    private var knownTone: Tone?

    /// Worked out when it is first needed. For a very large file that takes as long as drawing it once.
    var tone: Tone {
        if let known = lock.withLock({ knownTone }) { return known }
        return learnTone(from: bitmap(longestSide: 32))
    }

    /// Uses a picture of the whole artwork that is there anyway, which saves drawing it once more.
    @discardableResult
    func learnTone(from picture: CGImage?) -> Tone {
        let tone = Tone(of: picture)
        lock.withLock { knownTone = tone }
        return tone
    }

    static func load(_ url: URL, limit: Int) throws(SVGProblem) -> SVGArtwork {
        let data: Data
        do {
            if let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, bytes > limit {
                throw SVGProblem.tooBig(bytes: bytes, limit: limit)
            }
            data = try Data(contentsOf: url)
        } catch let problem as SVGProblem {
            throw problem
        } catch let error as CocoaError where error.code == .fileReadNoPermission {
            throw .noAccess
        } catch {
            throw .missing
        }
        return try SVGArtwork(data: data)
    }

    init(data: Data) throws(SVGProblem) {
        guard data.contains(where: { $0 > 0x20 }) else { throw .empty }
        guard let image = NSImage(data: data), image.isValid else {
            throw .broken(line: Self.firstMistake(in: data))
        }
        guard image.size.width > 0, image.size.height > 0 else { throw .empty }
        // The renderer draws what it can of a cut-off file. Showing half a drawing would hide the mistake.
        if let line = Self.firstMistake(in: data) { throw .broken(line: line) }
        image.cacheMode = .never
        self.image = image
        size = image.size
        byteCount = data.count
    }

    /// Draws the whole artwork into `rect` of the current graphics context.
    func draw(in rect: CGRect) {
        lock.withLock {
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
        }
    }

    /// Renders a window of the artwork to a transparent bitmap. `frame` is where the whole artwork lands,
    /// in pixels, before turning it clockwise around its middle.
    func bitmap(pixelsWide: Int, pixelsHigh: Int, frame: CGRect, quarterTurns: Int = 0) -> CGImage? {
        guard let context = CGContext.bitmap(width: pixelsWide, height: pixelsHigh) else { return nil }
        context.translateBy(x: frame.midX, y: frame.midY)
        context.rotate(by: -CGFloat(quarterTurns) * .pi / 2)
        context.translateBy(x: -frame.midX, y: -frame.midY)
        context.asCurrent { draw(in: frame) }
        return context.makeImage()
    }

    /// The whole artwork as a transparent bitmap whose longest side is `longestSide` pixels.
    func bitmap(longestSide: CGFloat, quarterTurns: Int = 0) -> CGImage? {
        let scale = longestSide / max(size.width, size.height)
        let drawn = CGSize(width: max(1, (size.width * scale).rounded()), height: max(1, (size.height * scale).rounded()))
        let turned = quarterTurns % 2 == 0 ? drawn : CGSize(width: drawn.height, height: drawn.width)
        let frame = CGRect(
            x: (turned.width - drawn.width) / 2, y: (turned.height - drawn.height) / 2,
            width: drawn.width, height: drawn.height)
        return bitmap(
            pixelsWide: Int(turned.width), pixelsHigh: Int(turned.height), frame: frame, quarterTurns: quarterTurns)
    }

    private static func firstMistake(in data: Data) -> Int? {
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        return parser.parse() ? nil : max(1, parser.lineNumber)
    }
}

extension CGContext {
    static func bitmap(width: Int, height: Int) -> CGContext? {
        CGContext(
            data: nil, width: max(1, width), height: max(1, height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    func asCurrent(_ draw: () -> Void) {
        // Background threads can go a long time without emptying their pool, and each drawing is large.
        autoreleasepool {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: self, flipped: false)
            draw()
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}

extension CGSize {
    /// The largest rect with this shape that fits in the middle of `bounds`.
    func fitted(in bounds: CGRect) -> CGRect {
        guard width > 0, height > 0 else { return bounds }
        let scale = min(bounds.width / width, bounds.height / height)
        let size = CGSize(width: width * scale, height: height * scale)
        return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
    }
}
