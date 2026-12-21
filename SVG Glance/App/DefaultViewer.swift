import AppKit
import UniformTypeIdentifiers

/// Whether SVG files open in SVGlance. It only changes when the user asks for it.
@MainActor
enum DefaultViewer {
    static var isSVGlance: Bool {
        NSWorkspace.shared.urlForApplication(toOpen: .svg).flatMap { Bundle(url: $0)?.bundleIdentifier } == Bundle.main.bundleIdentifier
    }

    static func makeSVGlance() async -> Bool {
        do {
            try await NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpen: .svg)
            return true
        } catch {
            return false
        }
    }
}
