import AppKit

/// Whether a drawing is mostly light, mostly dark, or has plenty of both.
enum Tone: Equatable {
    case light, dark, mixed

    init(light: Double, dark: Double) {
        switch (light >= 0.3, dark >= 0.3) {
        case (true, false): self = .light
        case (true, true): self = .mixed
        default: self = .dark
        }
    }

    init(of image: CGImage?) {
        let side = 32
        guard let image, let context = CGContext.bitmap(width: side, height: side) else { self = .dark; return }
        let bounds = CGRect(x: 0, y: 0, width: side, height: side)
        context.interpolationQuality = .medium
        context.draw(image, in: CGSize(width: image.width, height: image.height).fitted(in: bounds))
        guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { self = .dark; return }

        var light = 0.0, dark = 0.0, total = 0.0
        for y in 0..<side {
            for x in 0..<side {
                let pixel = pixels + y * context.bytesPerRow + x * 4
                let alpha = Double(pixel[3])
                guard alpha > 24 else { continue }
                // The colours are premultiplied, so dividing by alpha gives the real brightness, 0 to 1.
                let brightness = (0.2126 * Double(pixel[0]) + 0.7152 * Double(pixel[1]) + 0.0722 * Double(pixel[2])) / alpha
                total += alpha
                if brightness > 0.8 { light += alpha }
                if brightness < 0.4 { dark += alpha }
            }
        }
        self = total > 0 ? Tone(light: light / total, dark: dark / total) : .dark
    }
}

/// The checkerboard behind a drawing. `automatic` picks the one the drawing stands out on.
enum Backdrop: String, CaseIterable {
    case automatic, light, dark, grey

    var title: String {
        switch self {
        case .automatic: "Automatic"
        case .light: "Light"
        case .dark: "Dark"
        case .grey: "Grey"
        }
    }

    func resolved(for tone: Tone?) -> Backdrop {
        guard self == .automatic else { return self }
        return switch tone {
        case .light: .dark
        case .mixed: .grey
        case .dark, nil: .light
        }
    }

    /// Whether text on top of this backdrop should be white.
    var isDark: Bool { self == .dark }

    private var squares: (CGColor, CGColor) {
        switch self {
        case .dark: (CGColor(srgbRed: 0.227, green: 0.227, blue: 0.251, alpha: 1), CGColor(srgbRed: 0.271, green: 0.271, blue: 0.298, alpha: 1))
        case .grey: (CGColor(srgbRed: 0.604, green: 0.604, blue: 0.627, alpha: 1), CGColor(srgbRed: 0.651, green: 0.651, blue: 0.675, alpha: 1))
        case .light, .automatic: (CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1), CGColor(srgbRed: 0.937, green: 0.937, blue: 0.945, alpha: 1))
        }
    }

    func draw(in rect: CGRect, square: CGFloat, context: CGContext) {
        let (base, other) = squares
        context.setFillColor(base)
        context.fill(rect)
        var others: [CGRect] = []
        for row in 0..<Int((rect.height / square).rounded(.up)) {
            for column in 0..<Int((rect.width / square).rounded(.up)) where (row + column) % 2 == 1 {
                others.append(CGRect(
                    x: rect.minX + CGFloat(column) * square, y: rect.maxY - CGFloat(row + 1) * square,
                    width: square, height: square))
            }
        }
        context.saveGState()
        context.clip(to: rect)
        context.setFillColor(other)
        context.fill(others)
        context.restoreGState()
    }

    /// One repeatable piece of the pattern, for views that fill themselves with it.
    func tile(square: CGFloat) -> NSColor {
        let image = NSImage(size: NSSize(width: square * 2, height: square * 2), flipped: false) { rect in
            draw(in: rect, square: square, context: NSGraphicsContext.current!.cgContext)
            return true
        }
        return NSColor(patternImage: image)
    }
}
