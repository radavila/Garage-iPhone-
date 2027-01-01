import XCTest
@testable import Garage

/// Content rules for `content/movement-guides.json`. `MovementGuideParityTest.kt` checks the same file with the same lists.
final class MovementGuideContentTests: XCTestCase {
    private let catalog = MovementGuideCatalog.shared

    private static let requiredGlossaryKeys = [
        "score", "rpe", "rir", "sets_reps", "at_rpe", "time_domain", "estimated_1rm", "adapted",
    ]

    /// Branded methodology and program names. Matched as whole words, case-insensitive.
    static let bannedTerms = [
        "crossfit", "cross fit", "wod", "wods", "starting strength", "stronglifts", "5/3/1", "wendler",
        "p90x", "orangetheory", "f45", "les mills", "bodypump", "hyrox", "tabata", "murph", "beachbody",
        "insanity workout",
    ]

    /// Diagnostic or medical wording the guide must not use.
    static let medicalTerms = [
        "diagnose", "diagnosis", "injury", "injuries", "injured", "rehab", "rehabilitation", "therapy",
        "therapist", "physio", "treat", "treatment", "cure", "heal", "pain", "painful", "medical",
        "doctor", "physician", "sciatica", "hernia", "arthritis", "disc",
    ]

    func testBundledFileLoads() {
        XCTAssertEqual(catalog.document.version, 1)
        XCTAssertFalse(catalog.document.movements.isEmpty, "movement-guides.json is missing from the app bundle")
    }

    func testEveryCatalogMovementHasExactlyOneGuide() {
        let catalogKeys = SeedData.movements.map(\.key)
        let guideKeys = catalog.document.movements.map(\.key)
        XCTAssertEqual(catalogKeys.count, 46)
        XCTAssertEqual(Set(guideKeys).count, guideKeys.count, "duplicate guide keys")
        XCTAssertEqual(Set(guideKeys), Set(catalogKeys))
        for key in catalogKeys {
            XCTAssertNotNil(catalog.guide(for: key), "missing guide for \(key)")
        }
    }

    func testEveryGuideHasSummaryThreeCuesAndOneOrTwoFaults() {
        for guide in catalog.document.movements {
            let sentences = guide.summary
                .split(whereSeparator: { ".!?".contains($0) })
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            XCTAssertTrue((2...3).contains(sentences.count), "\(guide.key) summary has \(sentences.count) sentences")
            XCTAssertEqual(guide.cues.count, 3, "\(guide.key) cues")
            XCTAssertTrue(guide.cues.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty }, guide.key)
            XCTAssertTrue((1...2).contains(guide.faults.count), "\(guide.key) faults")
            for fault in guide.faults {
                XCTAssertFalse(fault.fault.isEmpty, guide.key)
                XCTAssertFalse(fault.fix.isEmpty, guide.key)
            }
        }
    }

    func testPatternArtMatchesCatalogPattern() {
        let patterns = Dictionary(uniqueKeysWithValues: SeedData.movements.map { ($0.key, $0.pattern) })
        for guide in catalog.document.movements {
            XCTAssertNotNil(MovementPattern(rawValue: guide.patternArt), "\(guide.key) patternArt")
            XCTAssertEqual(guide.artPattern, patterns[guide.key], guide.key)
        }
    }

    func testEasierAndHarderOptionsUseCatalogKeysAndEquipment() {
        let movementKeys = Set(SeedData.movements.map(\.key))
        let equipmentKeys = Set(SeedData.equipment.map(\.key))
        for guide in catalog.document.movements {
            XCTAssertFalse(guide.easier.isEmpty, "\(guide.key) easier")
            XCTAssertFalse(guide.harder.isEmpty, "\(guide.key) harder")
            for option in guide.easier + guide.harder {
                let hasKey = option.movementKey != nil
                let hasText = !(option.text ?? "").isEmpty
                XCTAssertTrue(hasKey != hasText, "\(guide.key) option needs exactly one of movementKey or text")
                if let key = option.movementKey {
                    XCTAssertTrue(movementKeys.contains(key), "\(guide.key) → unknown movement \(key)")
                    XCTAssertNotEqual(key, guide.key, "\(guide.key) points at itself")
                    XCTAssertNil(option.needs, "\(guide.key) → \(key) takes needs from the catalog")
                } else {
                    let needs = option.needs ?? []
                    XCTAssertFalse(needs.isEmpty, "\(guide.key) text option needs equipment")
                    for need in needs {
                        XCTAssertTrue(equipmentKeys.contains(need), "\(guide.key) → unknown equipment \(need)")
                    }
                }
            }
        }
    }

    func testGlossaryCoversRequiredTerms() {
        let keys = Set(catalog.glossary.map(\.key))
        for key in Self.requiredGlossaryKeys {
            XCTAssertTrue(keys.contains(key), "glossary missing \(key)")
        }
        XCTAssertTrue(catalog.glossary.allSatisfy { !$0.term.isEmpty && !$0.definition.isEmpty })
    }

    func testNoBrandedMethodologyNames() throws {
        let text = try rawContent()
        for term in Self.bannedTerms {
            XCTAssertFalse(containsWord(term, in: text), "banned term: \(term)")
        }
    }

    func testNoDiagnosticOrMedicalWording() throws {
        let text = try rawContent()
        for term in Self.medicalTerms {
            XCTAssertFalse(containsWord(term, in: text), "medical term: \(term)")
        }
    }

    private func rawContent() throws -> String {
        let url = try XCTUnwrap(Bundle.main.url(forResource: MovementGuideCatalog.resourceName, withExtension: "json"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func containsWord(_ term: String, in text: String) -> Bool {
        let pattern = "(?<![A-Za-z0-9])" + NSRegularExpression.escapedPattern(for: term) + "(?![A-Za-z0-9])"
        return text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
