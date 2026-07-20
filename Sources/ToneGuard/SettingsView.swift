import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: DetectionSettingsStore
    @State private var customPhrase = ""
    @State private var customCategory: ToxicityCategory = .insult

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

            Section {
                Button("Restore defaults", role: .destructive) { settings.reset() }
            }
        }
        .formStyle(.grouped)
        .padding()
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
}
