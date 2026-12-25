import Testing
@testable import MorseCore

@Test func gridOrderIsAToZThenDigits() {
    #expect(Morse.gridOrder.count == 36)
    #expect(String(Morse.gridOrder) == "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
}

@Test func kochOrderCoversEveryCharacterOnce() {
    #expect(String(Morse.kochOrder) == "KMRSUAPTLOWINJEF0YVG5Q9ZH38B7C1D6X24")
    #expect(Set(Morse.kochOrder) == Set(Morse.gridOrder))
}

@Test func knownCodes() {
    #expect(Morse.code(for: "K")?.elements == [.dash, .dot, .dash])
    #expect(Morse.code(for: "E")?.elements == [.dot])
    #expect(Morse.code(for: "0")?.elements == [.dash, .dash, .dash, .dash, .dash])
    #expect(Morse.code(for: "5")?.elements == [.dot, .dot, .dot, .dot, .dot])
    #expect(Morse.code(for: "k") == nil)
    #expect(Morse.code(for: "?") == nil)
}

@Test func displayUsesDashDotAndSpaces() {
    #expect(Morse.code(for: "K")?.display == "— · —")
    #expect(Morse.code(for: "E")?.display == "·")
}

@Test func everyGridCharacterHasACode() {
    for c in Morse.gridOrder { #expect(Morse.code(for: c) != nil, "\(c)") }
}

@Test func previousIsTheCharacterOneElementBack() {
    #expect(Morse.previous(of: "P") == "W")
    #expect(Morse.previous(of: "J") == "W")
    #expect(Morse.previous(of: "W") == "A")
    #expect(Morse.previous(of: "A") == "E")
    #expect(Morse.previous(of: "N") == "T")
    #expect(Morse.previous(of: "1") == "J")
    #expect(Morse.previous(of: "3") == "V")
    #expect(Morse.previous(of: "4") == "H")
    #expect(Morse.previous(of: "5") == "H")
    #expect(Morse.previous(of: "6") == "B")
    #expect(Morse.previous(of: "7") == "Z")
}

@Test func charactersWithNoTaughtCharacterOneElementBackHaveNoPrevious() {
    let withoutPrevious = Morse.gridOrder.filter { Morse.previous(of: $0) == nil }
    #expect(String(withoutPrevious) == "ET0289")
    #expect(Morse.previous(of: "?") == nil)
    #expect(Morse.previous(of: "p") == nil)
}

@Test func previousCodeIsTheCodeWithoutItsLastElement() throws {
    for character in Morse.gridOrder {
        guard let previous = Morse.previous(of: character) else { continue }
        let code = try #require(Morse.code(for: character))
        #expect(Morse.code(for: previous)?.elements == Array(code.elements.dropLast()), "\(character)")
    }
}
