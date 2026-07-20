import Foundation
import XCTest
@testable import ToneGuard

final class ToxicityDetectorTests: XCTestCase {
    private let detector = ToxicityDetector()

    func testDetectsBuiltInTermsWithCategories() {
        let matches = detector.detect(in: "That was a stupid idea. Please shut up.")

        XCTAssertEqual(matches.map(\.phrase), ["stupid", "shut up"])
        XCTAssertEqual(matches.map(\.category), [.insult, .hostility])
        XCTAssertTrue(matches.allSatisfy { !$0.reason.isEmpty })
    }

    func testHonorsCategoryAndSensitivitySettings() {
        var settings = DetectionSettings.default
        settings.enabledCategories = [.insult]
        settings.sensitivity = 0.90

        let matches = detector.detect(in: "dumb idiot damn", settings: settings)

        XCTAssertEqual(matches.map(\.phrase), ["idiot"])
    }

    func testDetectsCustomTermsCaseInsensitively() {
        var settings = DetectionSettings.default
        settings.customTerms = [CustomTerm(phrase: "not acceptable", category: .hostility)]

        let matches = detector.detect(in: "That is NOT ACCEPTABLE.", settings: settings)

        XCTAssertEqual(matches.count, 1)
        XCTAssertEqual(matches[0].phrase, "NOT ACCEPTABLE")
        XCTAssertTrue(matches[0].reason.contains("custom"))
    }

    func testAvoidsPartialWordFalsePositives() {
        let matches = detector.detect(in: "The shell command is harmless.")

        XCTAssertTrue(matches.isEmpty)
    }

    func testOnDeviceToneModelFlagsNegativeSentence() {
        var settings = DetectionSettings.default
        settings.enabledCategories = [.hostility]

        let matches = detector.detect(in: "I am extremely disappointed with this and you should be ashamed.", settings: settings)

        XCTAssertEqual(matches.count, 1)
        XCTAssertTrue(matches[0].reason.contains("on-device tone model"))
    }
}
