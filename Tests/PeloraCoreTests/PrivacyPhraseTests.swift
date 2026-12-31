import XCTest
@testable import PeloraCore

final class PrivacyPhraseTests: XCTestCase {
    func testMultipleLinesTrimAndDeduplicateWithoutSplittingNames() {
        let values = RedactionScanner.phrases(in: " Beacon Labs \r\n\nBEACON LABS\nR&D, Inc.\n  \n🚲")
        XCTAssertEqual(values, ["Beacon Labs", "R&D, Inc.", "🚲"])
    }

    func testLiteralCaseInsensitivePhrasesAndBuiltInPatternsCoexist() {
        let text = "🚲 a.b / A.B / azb / Beacon Labs / hello@example.com"
        let matches = RedactionScanner.scan(text, phrases: ["a.b", "beacon labs", ".*", ""])
        let phrases = matches.filter { $0.kind == .phrase }
        XCTAssertEqual(phrases.map(\.text), ["a.b", "A.B", "Beacon Labs"])
        XCTAssertTrue(matches.contains { $0.kind == .email })
        XCTAssertTrue(matches.allSatisfy { text[$0.range] == $0.text })
        XCTAssertTrue(RedactionScanner.scan("A.B").isEmpty)
    }

    func testNewCoversOnlyDeduplicatesRepeatedTextOnTheSameTakeAndTime() throws {
        let take = UUID()
        let mask = MaskRegion(takeID: take, sourceStart: 1, sourceEnd: 2,
                              rect: .unit, label: "phrase", blur: true)
        var manual = mask, camera = mask, face = mask, later = mask, anotherTake = mask
        manual.label = "manual"
        camera.label = "face-camera"
        face.label = "face"
        later.sourceStart = 3
        later.sourceEnd = 4
        anotherTake.takeID = UUID()
        let other = [manual, camera, face, later, anotherTake]
        XCTAssertEqual(RedactionScanner.newCovers([mask, mask], existing: other), [mask])
        var repeated = mask
        repeated.id = UUID()
        repeated.label = "email, phrase"
        XCTAssertTrue(RedactionScanner.newCovers([repeated], existing: other + [mask]).isEmpty)
        XCTAssertTrue(RedactionScanner.newCovers([], existing: other).isEmpty)
    }
}
