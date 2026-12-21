import SwiftUI

struct WelcomeView: View {
    let addFolder: () -> Void
    let close: () -> Void
    @State private var opensSVGs = false

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            Text("See every SVG in Finder")
                .font(.title2.bold())
            Text("White SVGs disappear on a white background. Pick a folder and SVGlance gives its SVG files icons you can see. The files stay on your Mac.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 18) {
                example("Before") { RoundedRectangle(cornerRadius: 10).fill(.white) }
                example("After") {
                    if let star = Self.star { Image(decorative: star, scale: 2) }
                }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Before, a blank icon. After, a white star on a dark tile.")
            if !DefaultViewer.isSVGlance {
                Toggle("Open SVG files with SVGlance", isOn: $opensSVGs)
            }
            HStack(spacing: 10) {
                Button("Not Now") { finish(then: close) }
                    .keyboardShortcut(.cancelAction)
                Button("Choose Folder…") { finish(then: addFolder) }
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
            .padding(.top, 6)
        }
        .padding(.horizontal, 36)
        .padding(.bottom, 28)
        .frame(width: 440)
    }

    private func finish(then next: @escaping () -> Void) {
        if opensSVGs { Task { _ = await DefaultViewer.makeSVGlance() } }
        next()
    }

    private func example(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 6) {
            content()
                .frame(width: 72, height: 72)
                .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.black.opacity(0.15), lineWidth: 0.5))
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }

    private static let star: CGImage? = {
        let svg = ##"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><path d="M32 6l8 18 20 2-15 13 4 19-17-10-17 10 4-19L4 26l20-2z" fill="#fff"/></svg>"##
        guard let artwork = try? SVGArtwork(data: Data(svg.utf8)), let context = CGContext.bitmap(width: 144, height: 144) else { return nil }
        IconTile.draw(artwork, in: CGRect(x: 0, y: 0, width: 144, height: 144), context: context)
        return context.makeImage()
    }()
}
