import Testing
@testable import PitchlyCore

@Test func letterBands() {
    #expect(Grade.letter(for: 100) == "A")
    #expect(Grade.letter(for: 90) == "A")
    #expect(Grade.letter(for: 89) == "B")
    #expect(Grade.letter(for: 80) == "B")
    #expect(Grade.letter(for: 79) == "C")
    #expect(Grade.letter(for: 70) == "C")
    #expect(Grade.letter(for: 69) == "D")
    #expect(Grade.letter(for: 60) == "D")
    #expect(Grade.letter(for: 59) == "F")
}

@Test func recentTrendTakesLastN() {
    #expect(Grade.recentTrend([10,20,30,40], limit: 3) == [20,30,40])
    #expect(Grade.recentTrend([5], limit: 3) == [5])
    #expect(Grade.recentTrend([1,2], limit: 5) == [1,2])
    #expect(Grade.recentTrend([1,2,3], limit: 0) == [])
    #expect(Grade.recentTrend([], limit: 3) == [])
}
