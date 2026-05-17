import Testing
@testable import PitchlyCore

@Test func letterBands() {
    #expect(Grade.letter(for: 90) == "A")
    #expect(Grade.letter(for: 89) == "B")
    #expect(Grade.letter(for: 70) == "C")
    #expect(Grade.letter(for: 59) == "F")
}

@Test func recentTrendTakesLastN() {
    #expect(Grade.recentTrend([10,20,30,40], limit: 3) == [20,30,40])
    #expect(Grade.recentTrend([5], limit: 3) == [5])
    #expect(Grade.recentTrend([], limit: 3) == [])
}
