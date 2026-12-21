import ServiceManagement

@MainActor
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ isOn: Bool) throws {
        try isOn ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
    }
}
