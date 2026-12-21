import AppKit

/// Shows one drawing on its backdrop. Drawing happens in the background; while a sharp picture is on its
/// way the last one is stretched, so zooming and panning never wait for a large file.
@MainActor
final class CanvasView: NSView {
    enum Content {
        case nothing
        case artwork(SVGArtwork)
        case message(title: String, detail: String)
    }

    var onZoomChange: () -> Void = {}
    var onStep: (Int) -> Void = { _ in }
    var onDrop: ([URL]) -> Void = { _ in }

    private(set) var geometry = CanvasGeometry()
    private(set) var artwork: SVGArtwork?
    var backdrop = Backdrop.automatic { didSet { updateBackdrop() } }
    /// The drawing that `picture` shows. While a new one is on its way the old one stays up, so nothing flashes.
    private var pictured: SVGArtwork?

    private let picture = CALayer()
    /// The part of the artwork `picture` shows, as fractions of its frame.
    private var picturedPart = CGRect.zero
    private var renderTask: Task<Void, Never>?
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let detailLabel = NSTextField(wrappingLabelWithString: "")
    private let messageStack = NSStackView()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        picture.contentsGravity = .resize
        picture.actions = ["bounds": NSNull(), "position": NSNull(), "contents": NSNull(), "hidden": NSNull()]
        layer?.addSublayer(picture)
        layer?.masksToBounds = true

        titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        detailLabel.textColor = .secondaryLabelColor
        for label in [titleLabel, detailLabel] {
            label.alignment = .center
            label.isSelectable = false
            label.widthAnchor.constraint(lessThanOrEqualToConstant: 320).isActive = true
        }
        messageStack.orientation = .vertical
        messageStack.spacing = 8
        messageStack.setViews([titleLabel, detailLabel], in: .center)
        messageStack.translatesAutoresizingMaskIntoConstraints = false
        messageStack.isHidden = true
        addSubview(messageStack)
        NSLayoutConstraint.activate([
            messageStack.centerXAnchor.constraint(equalTo: safeAreaLayoutGuide.centerXAnchor),
            messageStack.centerYAnchor.constraint(equalTo: safeAreaLayoutGuide.centerYAnchor),
        ])

        registerForDraggedTypes([.fileURL])
        setAccessibilityRole(.image)
        setAccessibilityElement(true)
        updateBackdrop()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func show(_ content: Content, name: String, keepingView: Bool = false) {
        renderTask?.cancel()
        artwork = nil
        messageStack.isHidden = true
        setAccessibilityLabel(name)
        switch content {
        case .nothing:
            break
        case .artwork(let artwork):
            self.artwork = artwork
            if !keepingView {
                geometry.quarterTurns = 0
                geometry.fit()
            }
            geometry.artwork = artwork.size
            setAccessibilityLabel("\(name), \(artwork.sizeText)")
        case .message(let title, let detail):
            titleLabel.stringValue = title
            detailLabel.stringValue = detail
            messageStack.isHidden = false
            setAccessibilityLabel("\(title). \(detail)")
        }
        if artwork == nil {
            pictured = nil
            picture.isHidden = true
            updateBackdrop()
        }
        update()
    }

    // MARK: Commands

    func zoom(by factor: CGFloat, around point: CGPoint? = nil) { change { $0.zoom(to: $0.scale * factor, around: point) } }
    func zoomToActualSize() { change { $0.zoom(to: 1) } }
    func zoomToFit() { change { $0.fit() } }

    func rotate() {
        picture.isHidden = true
        change {
            $0.quarterTurns = ($0.quarterTurns + 1) % 4
            $0.keepInReach()
        }
    }

    private func change(_ body: (inout CanvasGeometry) -> Void) {
        guard artwork != nil else { return }
        body(&geometry)
        update()
        onZoomChange()
    }

    // MARK: Drawing

    override func layout() {
        super.layout()
        let clear = safeAreaRect
        guard geometry.canvas != bounds || geometry.clear != clear else { return }
        geometry.canvas = bounds
        geometry.clear = clear
        geometry.keepInReach()
        update()
        onZoomChange()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateBackdrop()
        update()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBackdrop()
    }

    private func updateBackdrop() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = pictured.map { backdrop.resolved(for: $0.tone).tile(square: 16).cgColor }
                ?? NSColor.windowBackgroundColor.cgColor
        }
    }

    private func update() {
        placePicture()
        guard let artwork, bounds.width > 1, geometry.frame.width > 0 else { return }
        let geometry = geometry
        let screenScale = window?.backingScaleFactor ?? 2
        renderTask?.cancel()
        renderTask = Task { [weak self] in
            let result = await CanvasRenderer.shared.render(artwork, geometry: geometry, screenScale: screenScale)
            guard !Task.isCancelled, let self, let result else { return }
            self.picturedPart = result.part
            self.picture.contents = result.image
            self.picture.isHidden = false
            if self.pictured !== artwork {
                self.pictured = artwork
                self.updateBackdrop()
            }
            self.placePicture()
        }
    }

    private func placePicture() {
        guard pictured === artwork else { return }
        let frame = geometry.frame
        picture.frame = CGRect(
            x: frame.minX + picturedPart.minX * frame.width, y: frame.minY + picturedPart.minY * frame.height,
            width: picturedPart.width * frame.width, height: picturedPart.height * frame.height)
        // Past 8x, individual pixels of embedded pictures matter more than smoothness.
        picture.magnificationFilter = geometry.scale > 8 ? .nearest : .linear
    }

    // MARK: Mouse, trackpad and keys

    override var acceptsFirstResponder: Bool { true }

    override func magnify(with event: NSEvent) {
        zoom(by: 1 + event.magnification, around: convert(event.locationInWindow, from: nil))
    }

    override func smartMagnify(with event: NSEvent) { toggleFit(at: convert(event.locationInWindow, from: nil)) }

    override func scrollWheel(with event: NSEvent) {
        if event.modifierFlags.contains(.command) || event.modifierFlags.contains(.option) {
            zoom(by: exp(event.scrollingDeltaY * 0.01), around: convert(event.locationInWindow, from: nil))
        } else {
            change { $0.pan(by: CGPoint(x: event.scrollingDeltaX, y: -event.scrollingDeltaY)) }
        }
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        if event.clickCount == 2 { toggleFit(at: convert(event.locationInWindow, from: nil)) }
    }

    override func mouseDragged(with event: NSEvent) {
        change { $0.pan(by: CGPoint(x: event.deltaX, y: -event.deltaY)) }
    }

    private func toggleFit(at point: CGPoint) {
        change { $0.isFitted ? $0.zoom(to: $0.fitScale * 3, around: point) : $0.fit() }
    }

    override func keyDown(with event: NSEvent) {
        switch event.specialKey {
        case .leftArrow, .upArrow: onStep(-1)
        case .rightArrow, .downArrow: onStep(1)
        default: super.keyDown(with: event)
        }
    }

    // MARK: Dropping files

    private func svgs(in info: NSDraggingInfo) -> [URL] {
        let objects = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
        return (objects as? [URL] ?? []).filter(\.isSVG)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { svgs(in: sender).isEmpty ? [] : .copy }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = svgs(in: sender)
        guard !urls.isEmpty else { return false }
        onDrop(urls)
        return true
    }
}

/// Draws one picture at a time, and skips the ones nobody is waiting for any more.
private actor CanvasRenderer {
    static let shared = CanvasRenderer()

    struct Result: @unchecked Sendable {
        let image: CGImage
        let part: CGRect
    }

    func render(_ artwork: SVGArtwork, geometry: CanvasGeometry, screenScale: CGFloat) -> Result? {
        guard !Task.isCancelled else { return nil }
        let frame = geometry.frame
        // Only what is in view is drawn, so a deep zoom costs no more memory than the window itself.
        let visible = frame.intersection(geometry.canvas)
        guard !visible.isEmpty else { return nil }
        let wide = Int((visible.width * screenScale).rounded(.up)), high = Int((visible.height * screenScale).rounded(.up))

        let size = CGSize(width: geometry.artwork.width * geometry.scale, height: geometry.artwork.height * geometry.scale)
        let unturned = CGRect(
            x: (frame.midX - size.width / 2 - visible.minX) * screenScale, y: (frame.midY - size.height / 2 - visible.minY) * screenScale,
            width: size.width * screenScale, height: size.height * screenScale)
        guard let image = artwork.bitmap(pixelsWide: wide, pixelsHigh: high, frame: unturned, quarterTurns: geometry.quarterTurns)
        else { return nil }
        // Settle the tone here, so the main thread never has to draw a large file for it.
        if visible == frame { artwork.learnTone(from: image) } else { _ = artwork.tone }
        return Result(image: image, part: CGRect(
            x: (visible.minX - frame.minX) / frame.width, y: (visible.minY - frame.minY) / frame.height,
            width: visible.width / frame.width, height: visible.height / frame.height))
    }
}

extension SVGArtwork {
    var sizeText: String {
        let number = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1)).grouping(.never)
        return "\(Double(size.width).formatted(number)) × \(Double(size.height).formatted(number))"
    }
}
