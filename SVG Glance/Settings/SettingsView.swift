import SwiftUI

struct SettingsView: View {
    @ObservedObject var keeper: FolderKeeper
    @ObservedObject var spaceKey: SpaceKey
    @ObservedObject var updater: Updater

    @State private var opensSVGs = DefaultViewer.isSVGlance
    @State private var opensAtLogin = LoginItem.isOn
    @AppStorage(StatusMenu.visibleKey) private var showsMenuBarIcon = true
    @State private var isStopping = false
    @State private var folderToRemove: Places.Folder?
    @State private var problem: String?

    var body: some View {
        Form {
            finderIcons
            Section("Quick Look") {
                Toggle(isOn: Binding(get: { spaceKey.isOn }, set: { spaceKey.set($0) })) {
                    Text("Press Space on an SVG to see it clearly")
                    Text("macOS shows SVGs on white. SVGlance picks a background the drawing stands out on.")
                }
                if spaceKey.needsPermission {
                    LabeledContent {
                        Button("Open System Settings") { NSWorkspace.shared.open(Links.accessibilitySettings) }
                    } label: {
                        Label("Allow SVGlance under Accessibility", systemImage: "hand.raised")
                        Text("It needs this to see which file is selected in Finder.")
                    }
                }
            }
            Section("General") {
                LabeledContent("Open SVG files with SVGlance") {
                    if opensSVGs {
                        Text("On").foregroundStyle(.secondary)
                    } else {
                        Button("Turn On") {
                            Task {
                                if await !DefaultViewer.makeSVGlance() { problem = "macOS did not allow the change." }
                                opensSVGs = DefaultViewer.isSVGlance
                            }
                        }
                    }
                }
                Toggle("Open at login", isOn: Binding(get: { opensAtLogin }, set: { setOpensAtLogin($0) }))
                Toggle(isOn: $showsMenuBarIcon) {
                    Text("Show in the menu bar")
                    if !showsMenuBarIcon { Text("Open SVGlance again to come back here.") }
                }
                if updater.isAvailable {
                    Toggle("Update automatically", isOn: Binding(get: { updater.isAutomatic }, set: { updater.isAutomatic = $0 }))
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
        .task(id: keeper.status == .idle) { if keeper.status == .idle { await keeper.recount() } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            opensSVGs = DefaultViewer.isSVGlance
            opensAtLogin = LoginItem.isOn
            if !keeper.blocked.isEmpty { keeper.lookAgain() }
        }
        .confirmationDialog("Stop giving SVGs icons in your home folder?", isPresented: $isStopping) {
            Button("Remove the Icons") { keeper.stopCoveringHome(removingIcons: true) }
            Button("Keep the Icons") { keeper.stopCoveringHome(removingIcons: false) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your SVG files stay as they are.")
        }
        .confirmationDialog(
            "Stop watching \(folderToRemove?.name ?? "")?",
            isPresented: Binding(get: { folderToRemove != nil }, set: { if !$0 { folderToRemove = nil } }),
            presenting: folderToRemove
        ) { folder in
            Button("Remove the Icons") { keeper.remove(folder, removingIcons: true) }
            Button("Keep the Icons") { keeper.remove(folder, removingIcons: false) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Your SVG files stay as they are.")
        }
        .alert(problem ?? "", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {}
    }

    private var finderIcons: some View {
        Section {
            Toggle(isOn: Binding(get: { keeper.coversHome }, set: { $0 ? keeper.coverHome() : (isStopping = true) })) {
                Text("Show every SVG in Finder")
                Text(homeDetail)
            }
            if !keeper.blocked.isEmpty {
                LabeledContent {
                    Button("Open System Settings") { NSWorkspace.shared.open(Links.filesSettings) }
                } label: {
                    Label("No access to \(keeper.blocked.formatted(.list(type: .and)))", systemImage: "hand.raised")
                    Text("Allow SVGlance under Files & Folders to include it.")
                }
            }
            ForEach(keeper.folders) { folder in
                row(folder, detail: folder.isAvailable ? folder.shortPath : "Not connected") { folderToRemove = folder }
            }
            ForEach(keeper.leftOut) { folder in
                row(folder, detail: "Left out") { keeper.includeAgain(folder) }
            }
            HStack {
                Button(keeper.coversHome ? "Add Another Disk or Folder…" : "Add Folder…") {
                    if let urls = choose("Choose a folder. Its SVGs get icons you can see, and so do new ones.") { keeper.add(urls) }
                }
                if keeper.coversHome {
                    Button("Leave Out a Folder…") {
                        if let urls = choose("Choose a folder SVGlance should leave alone.") { keeper.leaveOut(urls) }
                    }
                }
            }
        } header: {
            Text("Finder Icons")
        } footer: {
            Text("Only the icons change. The drawings inside the files stay exactly as they are.")
                .font(.callout).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var homeDetail: String {
        switch keeper.status {
        case .working, .removing: return keeper.summary
        case .idle: break
        }
        guard keeper.isActive, let count = keeper.count else { return "Everywhere in your home folder, and new files too" }
        return "\(count.formatted()) SVG\(count == 1 ? "" : "s") found, and new files are added by themselves"
    }

    private func row(_ folder: Places.Folder, detail: String, remove: @escaping () -> Void) -> some View {
        LabeledContent {
            Button(action: remove) { Image(systemName: "minus.circle") }
                .buttonStyle(.borderless)
                .help("Remove \(folder.name) from the list")
                .accessibilityLabel("Remove \(folder.name) from the list")
        } label: {
            Text(folder.name)
            Text(detail).lineLimit(1).truncationMode(.middle)
        }
    }

    private func choose(_ message: String) -> [URL]? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.message = message
        panel.prompt = "Choose"
        return panel.runModal() == .OK ? panel.urls : nil
    }

    private func setOpensAtLogin(_ isOn: Bool) {
        do {
            try LoginItem.set(isOn)
        } catch {
            problem = "macOS did not allow the change. You can also set it in System Settings, under Login Items."
        }
        opensAtLogin = LoginItem.isOn
    }
}
