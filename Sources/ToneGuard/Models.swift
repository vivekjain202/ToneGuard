import Foundation

enum ToxicityCategory: String, CaseIterable, Identifiable, Codable, Hashable {
    case insult = "Insult"
    case hostility = "Hostile tone"
    case profanity = "Profanity"

    var id: String { rawValue }

    var colorName: String {
        switch self {
        case .insult: "orange"
        case .hostility: "red"
        case .profanity: "purple"
        }
    }

    var reason: String {
        switch self {
        case .insult: "This can read as a personal insult."
        case .hostility: "This can read as hostile or dismissive."
        case .profanity: "This may be inappropriate for a professional audience."
        }
    }
}

struct ToxicityMatch: Identifiable {
    let id = UUID()
    let range: NSRange
    let phrase: String
    let category: ToxicityCategory
    let confidence: Double
    let reason: String
}

extension ToxicityMatch: Equatable {
    static func == (lhs: ToxicityMatch, rhs: ToxicityMatch) -> Bool {
        lhs.range == rhs.range && lhs.phrase == rhs.phrase && lhs.category == rhs.category && lhs.confidence == rhs.confidence && lhs.reason == rhs.reason
    }
}

struct DetectionSnapshot {
    let text: String
    let matches: [ToxicityMatch]
    let applicationName: String
    let updatedAt: Date

    static let empty = DetectionSnapshot(text: "", matches: [], applicationName: "No active editor", updatedAt: .now)
}
