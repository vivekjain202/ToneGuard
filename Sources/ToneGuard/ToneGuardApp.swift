import SwiftUI

@main
struct ToneGuardApp: App {
    @NSApplicationDelegateAdaptor(ToneGuardAppDelegate.self) private var appDelegate
    @StateObject private var appModel = AppModel.shared

    var body: some Scene {
        MenuBarExtra("ToneGuard", systemImage: appModel.isMonitoring ? "shield.lefthalf.filled" : "shield") {
            MenuBarView(model: appModel)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(settings: appModel.monitor.settings)
                .frame(minWidth: 480, minHeight: 440)
        }
    }
}
