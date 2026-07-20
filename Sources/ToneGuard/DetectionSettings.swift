import Foundation

struct CustomTerm: Identifiable, Codable, Equatable {
    var id = UUID()
    var phrase: String
    var category: ToxicityCategory
}

struct DetectionSettings: Codable, Equatable {
    var enabledCategories: Set<ToxicityCategory> = Set(ToxicityCategory.allCases)
    /// Minimum model/rule confidence required to show a match, from 0.5 to 0.95.
    var sensitivity: Double = 0.65
    var isToneModelEnabled = true
    /// Sentiment at or below this value (-1 is most negative) is flagged.
    var negativeToneThreshold: Double = -0.45
    var excludedApplicationBundleIDs: [String] = []
    var customTerms: [CustomTerm] = []

    static let `default` = DetectionSettings()
}

@MainActor
final class DetectionSettingsStore: ObservableObject {
    @Published var value: DetectionSettings {
        didSet { save() }
    }

    private let storageKey = "toneguard.detection-settings.v1"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        guard let data = defaults.data(forKey: storageKey),
              let stored = try? JSONDecoder().decode(DetectionSettings.self, from: data) else {
            value = .default
            return
        }
        value = stored
    }

    func addCustomTerm(_ phrase: String, category: ToxicityCategory) {
        let cleaned = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty,
              !value.customTerms.contains(where: { $0.phrase.compare(cleaned, options: .caseInsensitive) == .orderedSame }) else { return }
        value.customTerms.append(CustomTerm(phrase: cleaned, category: category))
    }

    func removeCustomTerms(at offsets: IndexSet) {
        value.customTerms.remove(atOffsets: offsets)
    }

    func reset() { value = .default }

    func addExcludedApplication(bundleID: String) {
        let cleaned = bundleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleaned.isEmpty, !value.excludedApplicationBundleIDs.contains(cleaned) else { return }
        value.excludedApplicationBundleIDs.append(cleaned)
        value.excludedApplicationBundleIDs.sort()
    }

    func removeExcludedApplications(at offsets: IndexSet) {
        value.excludedApplicationBundleIDs.remove(atOffsets: offsets)
    }

    func removeExcludedApplication(bundleID: String) {
        value.excludedApplicationBundleIDs.removeAll { $0 == bundleID.lowercased() }
    }

    func excludes(bundleID: String?) -> Bool {
        guard let bundleID = bundleID?.lowercased() else { return false }
        return value.excludedApplicationBundleIDs.contains(bundleID)
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: storageKey)
    }
}
