import Foundation

/// Where the user wants icons: the whole home folder, single folders, and folders to leave out.
@MainActor
final class Places {
    struct Folder: Identifiable, Equatable {
        let id: String
        /// False when the folder is on a disk that is not connected, or was deleted.
        let isAvailable: Bool

        init(_ path: String) {
            id = path
            isAvailable = FileManager.default.fileExists(atPath: path)
        }

        var url: URL { URL(fileURLWithPath: id, isDirectory: true) }
        var name: String { FileManager.default.displayName(atPath: id) }
        var shortPath: String { (id as NSString).abbreviatingWithTildeInPath }
    }

    let home: String
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard, home: String = Places.realHome) {
        self.defaults = defaults
        self.home = home
    }

    var coversHome: Bool {
        get { defaults.bool(forKey: "coversHome") }
        set { defaults.set(newValue, forKey: "coversHome") }
    }

    var folders: [Folder] {
        get { read("folders") }
        set { write(newValue, "folders") }
    }

    var leftOut: [Folder] {
        get { read("leftOutFolders") }
        set { write(newValue, "leftOutFolders") }
    }

    /// iCloud Drive is inside Library, which is skipped otherwise.
    var scope: Scope {
        let home = Self.realPath(home)
        let whole = coversHome ? [home, home + "/Library/Mobile Documents/com~apple~CloudDocs"] : []
        var scope = Scope(roots: whole, leftOut: leftOut.map { Self.realPath($0.id) }, home: home)
        // A folder that is covered already does not need a second look.
        scope.roots += folders.map { Self.realPath($0.id) }.filter { !scope.covers($0) }
        scope.roots.removeAll { !FileManager.default.fileExists(atPath: $0) }
        return scope
    }

    /// macOS reports changes with every link in the path followed, so that is how places are compared.
    nonisolated static func realPath(_ path: String) -> String {
        guard let real = realpath(path, nil) else { return path }
        defer { free(real) }
        return String(cString: real)
    }

    private func read(_ key: String) -> [Folder] { (defaults.stringArray(forKey: key) ?? []).map(Folder.init) }

    private func write(_ folders: [Folder], _ key: String) {
        defaults.set(Set(folders.map(\.id)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }, forKey: key)
    }

    /// Trial builds can use a folder with sample files as their "home", so they never touch real files.
    nonisolated static var realHome: String {
        #if DEBUG
        if let home = ProcessInfo.processInfo.environment["SVGLANCE_TEST_HOME"] { return home }
        #endif
        return NSHomeDirectory()
    }
}
