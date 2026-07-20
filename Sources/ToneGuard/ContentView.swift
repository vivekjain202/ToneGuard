import SwiftUI

struct ContentView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var monitor: AccessibilityMonitor
    @ObservedObject private var logger: AppLogger

    init(model: AppModel) {
        self.model = model
        _monitor = ObservedObject(wrappedValue: model.monitor)
        _logger = ObservedObject(wrappedValue: AppLogger.shared)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .top) {
                Image(systemName: monitor.isMonitoring ? "shield.lefthalf.filled" : "shield")
                    .font(.system(size: 42))
                    .foregroundStyle(monitor.isMonitoring ? .red : .secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text("ToneGuard").font(.largeTitle.bold())
                    Text("Private, on-device writing safety")
                        .foregroundStyle(.secondary)
                    Text("Build \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown")")
                        .font(.caption.monospaced()).foregroundStyle(.tertiary)
                }
                Spacer()
                Toggle("Monitoring", isOn: Binding(get: { monitor.isMonitoring }, set: { _ in model.toggleMonitoring() }))
                    .toggleStyle(.switch)
                    .labelsHidden()
            }

            if !monitor.hasPermission {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Accessibility permission is required", systemImage: "lock.trianglebadge.exclamationmark")
                        .foregroundStyle(.orange)
                    Text("ToneGuard reads only the focused editable field through macOS Accessibility. It never sends text off your Mac.")
                        .font(.callout).foregroundStyle(.secondary)
                    HStack {
                        Button("Open Accessibility Settings") { monitor.openAccessibilitySettings() }
                        Button("Refresh status") { monitor.refreshPermission() }
                    }
                    Text("Enable this exact app: \(monitor.accessibilityClientPath)")
                        .font(.caption2.monospaced())
                        .textSelection(.enabled)
                    Text("Bundle ID: \(monitor.accessibilityClientIdentifier)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding()
                .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
            } else {
                HStack {
                    Label(monitor.isMonitoring ? "Watching focused text fields" : "Monitoring paused", systemImage: monitor.isMonitoring ? "eye.fill" : "pause.circle")
                    Spacer()
                    Text(monitor.snapshot.applicationName).foregroundStyle(.secondary)
                }
                .font(.callout)
            }

            Label(monitor.statusMessage, systemImage: monitor.isMonitoring ? "waveform.path.ecg" : "info.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            Divider()

            DetectionLab(settings: monitor.settings)

            DisclosureGroup("Diagnostics") {
                HStack {
                    Button("Copy logs") { logger.copyToPasteboard() }
                    Button("Reveal log file") { logger.revealLog() }
                }
                ScrollView {
                    Text(logger.entries.suffix(12).joined(separator: "\n"))
                        .font(.caption2.monospaced())
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(height: 105)
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                Text("Live detections").font(.headline)
                if monitor.snapshot.matches.isEmpty {
                    ContentUnavailableView("No toxic language detected", systemImage: "checkmark.shield", description: Text("Type in any accessible app to scan its focused text field."))
                        .frame(maxWidth: .infinity, minHeight: 140)
                } else {
                    ForEach(monitor.snapshot.matches) { match in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(match.phrase).fontWeight(.semibold)
                                Text(match.category.rawValue).foregroundStyle(.secondary)
                                Spacer()
                                Text("\(Int(match.confidence * 100))%")
                                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            Text(match.reason).font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 5)
                    }
                }
            }
            Text("Local-only MVP · Build \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown")")
                .font(.caption).foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(28)
        }
        .onAppear { model.startOnLaunch() }
        .onDisappear { monitor.stop() }
    }
}

private struct DetectionLab: View {
    @ObservedObject var settings: DetectionSettingsStore
    @State private var text = "Try a sentence here, such as: You are an idiot."
    private let detector = ToxicityDetector()

    private var matches: [ToxicityMatch] { detector.detect(in: text, settings: settings.value) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Live detection check").font(.headline)
            TextEditor(text: $text)
                .font(.body)
                .frame(height: 58)
                .padding(5)
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(.quaternary))
            HighlightedText(text: text, matches: matches)
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct HighlightedText: View {
    let text: String
    let matches: [ToxicityMatch]

    var body: some View {
        let attributed = NSMutableAttributedString(string: text)
        for match in matches {
            attributed.addAttribute(.backgroundColor, value: NSColor.systemRed.withAlphaComponent(0.28), range: match.range)
            attributed.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: match.range)
        }
        return Text(AttributedString(attributed))
    }
}

struct MenuBarView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var monitor: AccessibilityMonitor

    init(model: AppModel) {
        self.model = model
        _monitor = ObservedObject(wrappedValue: model.monitor)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("ToneGuard").font(.headline)
            Text(monitor.isMonitoring ? "Monitoring focused text" : "Monitoring paused")
                .foregroundStyle(.secondary)
            Button(monitor.isMonitoring ? "Pause monitoring" : "Start monitoring") { model.toggleMonitoring() }
            Button("Preview overlay (5 seconds)") { monitor.previewOverlay() }
            SettingsLink { Text("Detection Settings…") }
            Button("Open ToneGuard") {
                MainWindowController.shared.show()
            }
            Divider()
            Button("Quit") { NSApp.terminate(nil) }
        }
        .padding()
        .frame(width: 220)
    }
}
