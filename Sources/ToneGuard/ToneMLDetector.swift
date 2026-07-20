import Foundation
import NaturalLanguage

/// Uses macOS's built-in NaturalLanguage sentiment model. The model runs entirely
/// on-device and needs no model download, network request, or user text storage.
struct ToneMLDetector {
    func detectNegativeTone(in text: String, threshold: Double) -> [ToxicityMatch] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        var matches: [ToxicityMatch] = []

        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let sentence = String(text[range])
            guard let score = sentimentScore(for: sentence), score <= threshold else { return true }
            let nsRange = NSRange(range, in: text)
            let confidence = min(0.99, max(0.50, -score))
            matches.append(ToxicityMatch(
                range: nsRange,
                phrase: sentence.trimmingCharacters(in: .whitespacesAndNewlines),
                category: .hostility,
                confidence: confidence,
                reason: "The on-device tone model found this sentence strongly negative (sentiment \(String(format: "%.2f", score)))."
            ))
            return true
        }
        return matches
    }

    private func sentimentScore(for text: String) -> Double? {
        let tagger = NLTagger(tagSchemes: [.sentimentScore])
        tagger.string = text
        tagger.setLanguage(.english, range: text.startIndex..<text.endIndex)
        let (tag, _) = tagger.tag(at: text.startIndex, unit: .paragraph, scheme: .sentimentScore)
        guard let tag,
              let score = Double(tag.rawValue) else { return nil }
        return score
    }
}
