import AppKit
import Combine
import Sparkle

/// Keeps SVGlance up to date by itself, with Sparkle. An update only installs if it carries the project's signature.
@MainActor
final class Updater: NSObject, ObservableObject, SPUUpdaterDelegate, @preconcurrency SPUStandardUserDriverDelegate {
    /// Whether a window is open. An update waits until it is not in the way.
    var isBusy: () -> Bool = { false }

    private var controller: SPUStandardUpdaterController?
    private var installWaiting: (() -> Void)?

    /// Builds from source have another name and do not update themselves.
    var isAvailable: Bool { controller != nil }

    func start() {
        guard Bundle.main.bundleIdentifier == "com.svglance.app" || testFeed != nil else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: self)
    }

    var isAutomatic: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set {
            objectWillChange.send()
            controller?.updater.automaticallyChecksForUpdates = newValue
            controller?.updater.automaticallyDownloadsUpdates = newValue
        }
    }

    func checkNow() {
        NSApp.activate(ignoringOtherApps: true)
        controller?.checkForUpdates(nil)
    }

    /// Call this when a window closes.
    func installIfWaiting() {
        guard !isBusy(), let install = installWaiting else { return }
        installWaiting = nil
        install()
    }

    // A menu bar app is hardly ever quit, so waiting for that would mean waiting forever.
    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem, immediateInstallationBlock install: @escaping () -> Void) -> Bool {
        installWaiting = install
        installIfWaiting()
        return true
    }

    /// Trial builds can update from a feed of their own.
    private var testFeed: String? {
        #if DEBUG
        ProcessInfo.processInfo.environment["SVGLANCE_TEST_FEED"]
        #else
        nil
        #endif
    }

    func feedURLString(for updater: SPUUpdater) -> String? { testFeed }

    var supportsGentleScheduledUpdateReminders: Bool { true }
}
