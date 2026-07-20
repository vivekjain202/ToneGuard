import Foundation

/// Local, deterministic MVP detector. Replace this implementation with a bundled
/// Core ML classifier later while keeping the same `detect(in:)` interface.
struct ToxicityDetector {
    private let toneModel = ToneMLDetector()
    private let lexicon: [(phrase: String, category: ToxicityCategory, confidence: Double, reason: String)] = [
        ("idiot", .insult, 0.91, ToxicityCategory.insult.reason),
        ("stupid", .insult, 0.89, ToxicityCategory.insult.reason),
        ("moron", .insult, 0.91, ToxicityCategory.insult.reason),
        ("dumb", .insult, 0.78, ToxicityCategory.insult.reason),
        ("hate you", .hostility, 0.94, ToxicityCategory.hostility.reason),
        ("shut up", .hostility, 0.82, ToxicityCategory.hostility.reason),
        ("go away", .hostility, 0.67, ToxicityCategory.hostility.reason),
        ("damn", .profanity, 0.72, ToxicityCategory.profanity.reason),
        ("hell", .profanity, 0.55, ToxicityCategory.profanity.reason)
    ]

    func detect(in text: String, settings: DetectionSettings = .default) -> [ToxicityMatch] {
        let fullRange = NSRange(text.startIndex..., in: text)
        var matches: [ToxicityMatch] = []

        let terms = lexicon.filter { settings.enabledCategories.contains($0.category) } + settings.customTerms
            .filter { settings.enabledCategories.contains($0.category) }
            .map { ($0.phrase, $0.category, 1.0, "This is in your local custom blocked-word list.") }

        for entry in terms where entry.confidence >= settings.sensitivity {
            let escaped = NSRegularExpression.escapedPattern(for: entry.phrase)
            let pattern = "(?i)\\b" + escaped.replacingOccurrences(of: "\\ ", with: "\\s+") + "\\b"
            guard let expression = try? NSRegularExpression(pattern: pattern) else { continue }
            expression.enumerateMatches(in: text, range: fullRange) { result, _, _ in
                guard let result, let swiftRange = Range(result.range, in: text) else { return }
                matches.append(ToxicityMatch(
                    range: result.range,
                    phrase: String(text[swiftRange]),
                    category: entry.category,
                    confidence: entry.confidence,
                    reason: entry.reason
                ))
            }
        }
        if settings.isToneModelEnabled, settings.enabledCategories.contains(.hostility) {
            let toneMatches = toneModel.detectNegativeTone(in: text, threshold: settings.negativeToneThreshold)
            // A lexical term is more precise than a sentence-wide model match.
            for toneMatch in toneMatches where !matches.contains(where: { NSIntersectionRange($0.range, toneMatch.range).length > 0 }) {
                matches.append(toneMatch)
            }
        }

        let unique = Dictionary(grouping: matches, by: { "\($0.range.location):\($0.range.length):\($0.category.rawValue)" })
            .compactMap { $0.value.first }
        return unique.sorted { $0.range.location < $1.range.location }
    }
}
