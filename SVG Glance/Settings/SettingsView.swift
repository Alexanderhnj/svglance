import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var keeper: FolderKeeper
    let addFolder: () -> Void

    @State private var opensSVGs = DefaultViewer.isSVGlance
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @AppStorage(UpdateChecker.enabledKey) private var checksForUpdates = true
    @State private var folderToRemove: FolderStore.Folder?
    @State private var problem: String?

    var body: some View {
        Form {
            Section {
                if keeper.folders.isEmpty {
                    VStack(spacing: 6) {
                        Text("No folders yet").font(.headline)
                        Text("Add a folder to give its SVG files icons you can see.").foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                ForEach(keeper.folders) { folder in
                    LabeledContent {
                        Button("Remove…") { folderToRemove = folder }
                            .accessibilityLabel("Remove \(folder.name)")
                    } label: {
                        Text(folder.name)
                        Text(detail(for: folder)).lineLimit(1).truncationMode(.middle)
                    }
                }
                Button("Add Folder…", action: addFolder)
            } header: {
                Text("Folders")
            } footer: {
                Text("SVGlance adds icons to the SVG files in these folders and keeps them up to date. The drawings are never changed.")
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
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
                Toggle(isOn: Binding(get: { opensAtLogin }, set: { setOpensAtLogin($0) })) {
                    Text("Open at login")
                    Text("So new files get icons after a restart")
                }
                Toggle(isOn: $checksForUpdates) {
                    Text("Check for updates once a day")
                    Text("Asks GitHub for the latest version number")
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
        .task(id: keeper.status == .idle) { await keeper.recount() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            opensSVGs = DefaultViewer.isSVGlance
            opensAtLogin = SMAppService.mainApp.status == .enabled
        }
        .confirmationDialog(
            "Stop watching \(folderToRemove?.name ?? "")?",
            isPresented: Binding(get: { folderToRemove != nil }, set: { if !$0 { folderToRemove = nil } }),
            presenting: folderToRemove
        ) { folder in
            Button("Keep the Icons") { keeper.remove(folder, removingIcons: false) }
            Button("Remove the Icons Too") { keeper.remove(folder, removingIcons: true) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Your SVG files stay as they are.")
        }
        .alert(problem ?? "", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {}
    }

    private func detail(for folder: FolderStore.Folder) -> String {
        guard folder.isAvailable else { return "Not connected" }
        guard let count = keeper.counts[folder.id] else { return folder.shortPath }
        return "\(folder.shortPath), \(count) SVG\(count == 1 ? "" : "s")"
    }

    private func setOpensAtLogin(_ isOn: Bool) {
        do {
            try isOn ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
        } catch {
            problem = "macOS did not allow the change. You can also set it in System Settings, under Login Items."
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}
