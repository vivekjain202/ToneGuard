import Foundation
import Combine

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()
    @Published private(set) var monitor = AccessibilityMonitor()
    private var monitorChanges: AnyCancellable?

    private init() {
        monitorChanges = monitor.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    var isMonitoring: Bool { monitor.isMonitoring }

    /// Called when the native app starts. This intentionally prompts before the
    /// user needs to interact with the main window.
    func startOnLaunch() {
        monitor.start()
    }

    func toggleMonitoring() {
        monitor.isMonitoring ? monitor.stop() : monitor.start()
    }
}
