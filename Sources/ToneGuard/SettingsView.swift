import SwiftUI

struct SettingsView: View {
    @ObservedObject var monitor: AccessibilityMonitor
    @ObservedObject var settings: DetectionSettingsStore
    @State private var customPhrase = ""
    @State private var customCategory: ToxicityCategory = .insult
    @State private var bundleID = ""
    @State private var installedApps: [ApplicationOption] = []
    @State private var selectedApplicationID = ""

    init(monitor: AccessibilityMonitor) {
        self.monitor = monitor
        _settings = ObservedObject(wrappedValue: monitor.settings)
    }

    var body: some View {
        Form {
            Section("Detection categories") {
                ForEach(ToxicityCategory.allCases) { category in
                    Toggle(category.rawValue, isOn: categoryBinding(category))
                }
            }

            Section("Sensitivity") {
                HStack {
                    Slider(value: sensitivityBinding, in: 0.5...0.95, step: 0.05)
                    Text("\(Int(settings.value.sensitivity * 100))%")
                        .frame(width: 42, alignment: .trailing)
                        .monospacedDigit()
                }
                Text("Higher values flag only stronger matches. Your custom terms always match.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("On-device tone model") {
                Toggle("Detect negative sentence tone", isOn: toneModelBinding)
                if settings.value.isToneModelEnabled {
                    HStack {
                        Text("Negative-tone threshold")
                        Slider(value: toneThresholdBinding, in: -0.90 ... -0.20, step: 0.05)
                        Text(String(format: "%.2f", settings.value.negativeToneThreshold))
                            .frame(width: 42, alignment: .trailing)
                            .monospacedDigit()
                    }
                    Text("Lower values flag only more strongly negative sentences. This uses Apple's local NaturalLanguage model.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            Section("Custom blocked words") {
                HStack {
                    TextField("Word or phrase", text: $customPhrase)
                    Picker("Category", selection: $customCategory) {
                        ForEach(ToxicityCategory.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                    Button("Add") {
                        settings.addCustomTerm(customPhrase, category: customCategory)
                        customPhrase = ""
                    }
                    .disabled(customPhrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                List {
                    ForEach(settings.value.customTerms) { term in
                        HStack {
                            Text(term.phrase)
                            Spacer()
                            Text(term.category.rawValue).foregroundStyle(.secondary)
                        }
                    }
                    .onDelete(perform: settings.removeCustomTerms)
                }
                .frame(minHeight: 100)
            }

            Section("Excluded applications") {
                Text("Excluded apps are never read, scored, or overlaid.")
                    .font(.caption).foregroundStyle(.secondary)
                if let lastBundleID = monitor.lastExternalApplicationBundleID {
                    Button("Exclude \(monitor.lastExternalApplicationName)") {
                        settings.addExcludedApplication(bundleID: lastBundleID)
                    }
                    .disabled(settings.excludes(bundleID: lastBundleID))
                }
                HStack {
                    Picker("Installed app", selection: $selectedApplicationID) {
                        Text("Select an installed app").tag("")
                        ForEach(installedApps) { app in
                            Text("\(app.name) — \(app.bundleID)").tag(app.bundleID)
                        }
                    }
                    Button("Refresh") { refreshInstalledApps() }
                    Button("Exclude") {
                        settings.addExcludedApplication(bundleID: selectedApplicationID)
                    }
                    .disabled(selectedApplicationID.isEmpty || settings.excludes(bundleID: selectedApplicationID))
                }
                HStack {
                    TextField("Bundle ID, e.g. com.example.app", text: $bundleID)
                    Button("Add") {
                        settings.addExcludedApplication(bundleID: bundleID)
                        bundleID = ""
                    }
                    .disabled(bundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                List {
                    ForEach(settings.value.excludedApplicationBundleIDs, id: \.self) { id in
                        HStack {
                            Text(installedApps.first(where: { $0.bundleID == id })?.name ?? id)
                            Spacer()
                            Text(id).font(.caption.monospaced()).foregroundStyle(.secondary)
                            Button(role: .destructive) {
                                settings.removeExcludedApplication(bundleID: id)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help("Remove exclusion")
                        }
                    }
                    .onDelete(perform: settings.removeExcludedApplications)
                }
                .frame(minHeight: 90)
            }

            Section {
                Button("Restore defaults", role: .destructive) { settings.reset() }
            }
        }
        .formStyle(.grouped)
        .padding()
        .onAppear { refreshInstalledApps() }
    }

    private func categoryBinding(_ category: ToxicityCategory) -> Binding<Bool> {
        Binding(
            get: { settings.value.enabledCategories.contains(category) },
            set: { enabled in
                if enabled { settings.value.enabledCategories.insert(category) }
                else { settings.value.enabledCategories.remove(category) }
            }
        )
    }

    private var sensitivityBinding: Binding<Double> {
        Binding(get: { settings.value.sensitivity }, set: { settings.value.sensitivity = $0 })
    }

    private var toneModelBinding: Binding<Bool> {
        Binding(get: { settings.value.isToneModelEnabled }, set: { settings.value.isToneModelEnabled = $0 })
    }

    private var toneThresholdBinding: Binding<Double> {
        Binding(get: { settings.value.negativeToneThreshold }, set: { settings.value.negativeToneThreshold = $0 })
    }

    private func refreshInstalledApps() {
        installedApps = ApplicationCatalog.discover()
    }
}
