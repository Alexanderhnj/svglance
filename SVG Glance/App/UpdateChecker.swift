import AppKit

/// Asks GitHub for the newest version number, at most once a day, and only if that is switched on.
@MainActor
final class UpdateChecker {
    struct Release: Decodable, Equatable, Sendable {
        let tagName: String
        let htmlURL: URL

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
        }

        var version: String { tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV")) }
    }

    static let enabledKey = "checkForUpdates"
    private static let lastCheckKey = "SVGlanceLastUpdateCheck"
    private static let address = URL(string: "https://api.github.com/repos/Alexanderhnj/svglance/releases/latest")!

    private(set) var newRelease: Release?
    private var timer: Timer?

    static var currentVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }

    func start() {
        UserDefaults.standard.register(defaults: [Self.enabledKey: true])
        Task { await checkIfDue() }
        timer = .scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.checkIfDue() }
        }
    }

    private func checkIfDue() async {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: Self.enabledKey) else { return }
        if let last = defaults.object(forKey: Self.lastCheckKey) as? Date, Date().timeIntervalSince(last) < 24 * 3600 { return }
        // A background check never interrupts. A new version shows up as a line in the menu.
        _ = try? await fetch()
    }

    private func fetch() async throws -> Release? {
        var request = URLRequest(url: Self.address, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.setValue("SVGlance", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let release = try JSONDecoder().decode(Release.self, from: data)
        UserDefaults.standard.set(Date(), forKey: Self.lastCheckKey)
        newRelease = Self.isNewer(release.version, than: Self.currentVersion) ? release : nil
        return newRelease
    }

    /// The menu command. This one always answers.
    func checkNow() {
        Task {
            let alert = NSAlert()
            do {
                if let release = try await fetch() {
                    alert.messageText = "SVGlance \(release.version) is ready"
                    alert.informativeText = "You have \(Self.currentVersion). The download page opens in your browser."
                    alert.addButton(withTitle: "Download…")
                    alert.addButton(withTitle: "Later")
                    NSApp.activate(ignoringOtherApps: true)
                    if alert.runModal() == .alertFirstButtonReturn { openNewRelease() }
                    return
                }
                alert.messageText = "You have the newest version"
                alert.informativeText = "SVGlance \(Self.currentVersion)"
            } catch {
                alert.messageText = "Could not check for updates"
                alert.informativeText = "GitHub did not answer. Try again in a while."
            }
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    func openNewRelease() {
        // Only ever open this project's own page, whatever the answer said.
        let page = newRelease?.htmlURL
        let isOurs = page?.scheme == "https" && page?.host == "github.com" && page?.path.lowercased().hasPrefix("/alexanderhnj/svglance/") == true
        NSWorkspace.shared.open(isOurs ? page! : Links.releases)
    }

    nonisolated static func isNewer(_ candidate: String, than current: String) -> Bool {
        func parts(_ text: String) -> [Int] { text.split(separator: "-")[0].split(separator: ".").map { Int($0) ?? 0 } }
        guard candidate.first?.isNumber == true, current.first?.isNumber == true else { return false }
        let new = parts(candidate), old = parts(current)
        for index in 0..<max(new.count, old.count) {
            let left = index < new.count ? new[index] : 0, right = index < old.count ? old[index] : 0
            if left != right { return left > right }
        }
        return false
    }
}

enum Links {
    static let project = URL(string: "https://github.com/Alexanderhnj/svglance")!
    static let releases = URL(string: "https://github.com/Alexanderhnj/svglance/releases/latest")!
    static let privacy = URL(string: "https://github.com/Alexanderhnj/svglance/blob/main/PRIVACY.md")!
    static let report = URL(string: "https://github.com/Alexanderhnj/svglance/issues/new/choose")!
}
