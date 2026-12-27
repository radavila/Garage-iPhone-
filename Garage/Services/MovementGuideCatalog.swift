import Foundation

/// Bundled, read-only movement guide content from `content/movement-guides.json`.
/// The same file ships in the Android app's assets.
struct MovementGuideDocument: Decodable, Equatable {
    var version: Int
    var movements: [MovementGuide]
    var glossary: [GlossaryTerm]

    static let empty = MovementGuideDocument(version: 0, movements: [], glossary: [])
}

struct MovementGuide: Decodable, Equatable, Identifiable {
    var key: String
    var patternArt: String
    var summary: String
    var cues: [String]
    var faults: [MovementGuideFault]
    var easier: [MovementGuideOption]
    var harder: [MovementGuideOption]

    var id: String { key }

    var artPattern: MovementPattern {
        MovementPattern(rawValue: patternArt) ?? .core
    }
}

struct MovementGuideFault: Decodable, Equatable, Hashable {
    var fault: String
    var fix: String
}

/// Either a catalog movement (`movementKey`) or plain text with the equipment it `needs`.
struct MovementGuideOption: Decodable, Equatable, Hashable {
    var movementKey: String?
    var text: String?
    var needs: [String]?
}

struct GlossaryTerm: Decodable, Equatable, Identifiable {
    var key: String
    var term: String
    var definition: String

    var id: String { key }
}

struct MovementGuideCatalog {
    static let resourceName = "movement-guides"

    static let shared = MovementGuideCatalog(bundle: .main)

    let document: MovementGuideDocument
    private let guidesByKey: [String: MovementGuide]
    private let termsByKey: [String: GlossaryTerm]

    init(document: MovementGuideDocument) {
        self.document = document
        guidesByKey = Dictionary(document.movements.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        termsByKey = Dictionary(document.glossary.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
    }

    init(data: Data) throws {
        self.init(document: try JSONDecoder().decode(MovementGuideDocument.self, from: data))
    }

    init(bundle: Bundle) {
        guard let url = bundle.url(forResource: Self.resourceName, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? MovementGuideCatalog(data: data) else {
            self.init(document: .empty)
            return
        }
        self = catalog
    }

    var glossary: [GlossaryTerm] { document.glossary }

    func guide(for movementKey: String) -> MovementGuide? {
        guidesByKey[movementKey]
    }

    func term(_ key: String) -> GlossaryTerm? {
        termsByKey[key]
    }

    /// First cue for the Watch slot line.
    func firstCue(for movementKey: String) -> String? {
        guidesByKey[movementKey]?.cues.first
    }
}
