import AppKit
import ApplicationServices
import Foundation

@MainActor
final class AccessibilityMonitor: ObservableObject {
    @Published private(set) var snapshot = DetectionSnapshot.empty
    @Published private(set) var hasPermission = AXIsProcessTrusted()
    @Published private(set) var isMonitoring = false
    @Published private(set) var statusMessage = "Waiting to monitor a focused editor."
    @Published private(set) var lastExternalApplicationName = "No external app scanned yet"
    @Published private(set) var lastExternalApplicationBundleID: String?
    let accessibilityClientPath = Bundle.main.bundleURL.path
    let accessibilityClientIdentifier = Bundle.main.bundleIdentifier ?? "Missing bundle identifier"
    let settings = DetectionSettingsStore()

    private let detector = ToxicityDetector()
    private var timer: Timer?
    private var permissionTimer: Timer?
    private var overlay: HighlightOverlayController?
    private var lastText = ""
    private var lastLoggedDiagnostic = ""
    private let permissionPromptKey = "toneguard.accessibility-prompt-shown.v1"
    private let permissionMarkerName = "accessibility-prompt-shown"

    func requestPermission(forcePrompt: Bool = false) {
        hasPermission = AXIsProcessTrusted()
        record("Permission check: trusted=\(hasPermission), forcePrompt=\(forcePrompt).")
        guard !hasPermission else {
            start()
            return
        }
        let hasPromptedBefore = UserDefaults.standard.bool(forKey: permissionPromptKey) || permissionMarkerExists()
        guard forcePrompt || !hasPromptedBefore else {
            statusMessage = "Accessibility permission is needed. Enable ToneGuard in System Settings."
            beginPermissionPolling()
            return
        }

        // Use the documented raw key rather than importing the mutable C global
        // under Swift 6's strict concurrency checking.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        markPermissionPromptShown()
        hasPermission = AXIsProcessTrustedWithOptions(options)
        guard !hasPermission else {
            start()
            return
        }
        beginPermissionPolling()
    }

    private func beginPermissionPolling() {
        // macOS does not provide a callback when the user flips the switch in
        // System Settings, so briefly poll and begin monitoring automatically.
        permissionTimer?.invalidate()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.hasPermission = AXIsProcessTrusted()
                if self.hasPermission { self.start() }
            }
        }
    }

    func start() {
        hasPermission = AXIsProcessTrusted()
        record("Start requested: trusted=\(hasPermission).")
        guard hasPermission else {
            requestPermission(forcePrompt: false)
            return
        }
        permissionTimer?.invalidate()
        permissionTimer = nil
        guard !isMonitoring else { return }
        isMonitoring = true
        record("Monitoring started.")
        statusMessage = "Monitoring the focused editable field."
        overlay = HighlightOverlayController()
        pollFocusedEditor()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pollFocusedEditor() }
        }
    }

    func refreshPermission() {
        hasPermission = AXIsProcessTrusted()
        record("Manual permission refresh: trusted=\(hasPermission).")
        if hasPermission { start() }
        else { statusMessage = "Accessibility permission is not active for this ToneGuard app bundle." }
    }

    func previewOverlay() {
        guard isMonitoring else {
            statusMessage = "Start monitoring before running the overlay preview."
            record("Overlay preview skipped: monitoring is not active.")
            return
        }
        overlay?.showPreview()
        statusMessage = "Overlay preview requested: a large red rectangle should appear for 5 seconds."
        record(overlay?.lastDiagnostic ?? "Overlay preview failed: overlay controller missing.")
    }

    func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        permissionTimer?.invalidate()
        permissionTimer = nil
        isMonitoring = false
        statusMessage = "Monitoring paused."
        overlay?.hide()
        overlay = nil
        snapshot = .empty
        lastText = ""
    }

    private func pollFocusedEditor() {
        guard AXIsProcessTrusted() else {
            hasPermission = false
            statusMessage = "Accessibility permission was removed."
            stop()
            return
        }

        // Never place the system-wide overlay over ToneGuard itself. The app has
        // its own editable live-test field and must remain fully interactive.
        // Preserve the last external detection so its details/suggestion remain
        // available while the user brings ToneGuard forward to inspect them.
        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Bundle.main.bundleIdentifier {
            statusMessage = snapshot.matches.isEmpty
                ? "ToneGuard is active. Use the live test field below, or focus another app to scan it."
                : "ToneGuard is active. Showing the last detection; focus another app to resume scanning."
            overlay?.hide()
            return
        }

        let frontmost = NSWorkspace.shared.frontmostApplication
        lastExternalApplicationName = frontmost?.localizedName ?? "Unknown app"
        lastExternalApplicationBundleID = frontmost?.bundleIdentifier
        if settings.excludes(bundleID: frontmost?.bundleIdentifier) {
            statusMessage = "\(lastExternalApplicationName) is excluded from ToneGuard scanning."
            clearIfNeeded()
            return
        }

        if isTerminalTranscriptApp() {
            statusMessage = "Terminal transcript scanning is disabled: macOS exposes its full window instead of the current input line."
            clearIfNeeded()
            return
        }

        let system = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let element = focused else {
            statusMessage = "No focused Accessibility element."
            clearIfNeeded()
            return
        }
        guard CFGetTypeID(element) == AXUIElementGetTypeID() else {
            statusMessage = "Focused item is not an editable Accessibility element."
            clearIfNeeded()
            return
        }
        let editor = (element as! AXUIElement)
        guard isSupportedEditor(editor) else {
            record("Unsupported focused editor in \(frontmostAppName()).")
            statusMessage = "\(frontmostAppName()) does not expose a supported editable field."
            clearIfNeeded()
            return
        }
        guard let text = stringAttribute(kAXValueAttribute as CFString, from: editor), !text.isEmpty else {
            statusMessage = "Focused editor is empty or does not expose text."
            clearIfNeeded()
            return
        }

        let matches = detector.detect(in: text, settings: settings.value)
        let appName = lastExternalApplicationName
        let overlayVisible = overlay?.show(matches: matches, in: editor) ?? false
        record("Focused app=\(appName), matches=\(matches.count), overlayVisible=\(overlayVisible). \(overlay?.lastDiagnostic ?? "Overlay controller missing.")")
        if matches.isEmpty {
            statusMessage = "Scanning text in \(appName): no detection."
        } else if overlayVisible {
            statusMessage = "Detected \(matches.count) item(s) in \(appName) and displayed the highlight."
        } else {
            statusMessage = "Detected \(matches.count) item(s) in \(appName), but this editor does not expose text-range bounds for an overlay."
        }
        if text != lastText || snapshot.matches != matches || snapshot.applicationName != appName {
            snapshot = DetectionSnapshot(text: text, matches: matches, applicationName: appName, updatedAt: .now)
            lastText = text
        }
    }

    private func clearIfNeeded() {
        guard !lastText.isEmpty else { return }
        lastText = ""
        snapshot = .empty
        overlay?.hide()
    }

    private func stringAttribute(_ attribute: CFString, from element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success else { return nil }
        return value as? String
    }

    /// Avoid static labels, buttons, and secure/password fields even when an app
    /// happens to expose a string value for them.
    private func isSupportedEditor(_ element: AXUIElement) -> Bool {
        let role = stringAttribute(kAXRoleAttribute as CFString, from: element)
        let allowedRoles = [kAXTextFieldRole as String, kAXTextAreaRole as String, kAXComboBoxRole as String, "AXSearchField"]
        guard let role, allowedRoles.contains(role) else { return false }
        let subrole = stringAttribute(kAXSubroleAttribute as CFString, from: element)
        return subrole != "AXSecureTextField"
    }

    private func isTerminalTranscriptApp() -> Bool {
        let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        return ["com.apple.Terminal", "com.googlecode.iterm2"].contains(bundleID)
    }

    private func frontmostAppName() -> String {
        NSWorkspace.shared.frontmostApplication?.localizedName ?? "Unknown app"
    }

    /// Keep the guard outside the preferences domain as well. This protects
    /// against local development bundles whose defaults container is reset.
    private func permissionMarkerExists() -> Bool {
        guard let url = permissionMarkerURL() else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    private func markPermissionPromptShown() {
        UserDefaults.standard.set(true, forKey: permissionPromptKey)
        guard let url = permissionMarkerURL() else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: url.path, contents: Data())
    }

    private func permissionMarkerURL() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("ToneGuard", isDirectory: true)
            .appendingPathComponent(permissionMarkerName)
    }

    private func record(_ message: String) {
        guard message != lastLoggedDiagnostic else { return }
        lastLoggedDiagnostic = message
        AppLogger.shared.log(message)
    }
}
