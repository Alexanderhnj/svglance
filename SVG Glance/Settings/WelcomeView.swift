import SwiftUI

struct WelcomeView: View {
    let turnOn: () -> Void
    let choose: () -> Void
    let useSpaceKey: () -> Void
    @State private var opensAtLogin = true
    @State private var opensSVGs = false
    @State private var usesSpaceKey = false

    /// macOS can still show blue the first time a new app opens. A colour picked in System Settings always wins.
    private let accent = UserDefaults.standard.object(forKey: "AppleAccentColor") == nil ? Color("AccentColor") : nil

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            Text("See every SVG in Finder")
                .font(.title2.bold())
            Text("White SVGs disappear on a white background. SVGlance gives every SVG in your home folder an icon you can see, and new files too. Everything stays on your Mac.")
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
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Open at login, so new files get icons too", isOn: $opensAtLogin)
                Toggle("Show SVGs clearly when you press Space, too", isOn: $usesSpaceKey)
                    .help("macOS asks you to allow SVGlance under Accessibility")
                if !DefaultViewer.isSVGlance { Toggle("Open SVG files with SVGlance", isOn: $opensSVGs) }
            }
            .tint(accent)
            HStack(spacing: 10) {
                Button("Choose Folders Instead…") { finish(then: choose) }
                Button("Turn On") { finish(then: turnOn) }
                    .keyboardShortcut(.defaultAction)
                    .tint(accent)
            }
            .controlSize(.large)
            .padding(.top, 6)
            Text("macOS may ask if SVGlance can use your Desktop, Documents and Downloads folders.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 36)
        .padding(.bottom, 28)
        .frame(width: 440)
    }

    private func finish(then next: @escaping () -> Void) {
        if opensAtLogin { try? LoginItem.set(true) }
        if usesSpaceKey { useSpaceKey() }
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
