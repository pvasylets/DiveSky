import DiveSkyCore
import Testing

@Test func reviewHighlightsAddedFiguresOnceInReadingOrder() {
    let request = "Пригласи команду на встречу 16.12.2026 в 14:30."
    let draft = "Встреча 16.12.2026 в 14:30. Сбор в 10:00, зал 17. Напоминаю, в 10:00!"
    #expect(DraftReview.newNumbers(in: draft, comparedWith: request) == ["10:00", "17"])
    #expect(DraftReview.newNumbers(in: "The budget is 125.50, up 12%.", comparedWith: "Use 125.50 and 12.") == ["12%"])
}

@Test func reviewPreservesFormattedValuesAndUnicodeDigits() {
    #expect(DraftReview.newNumbers(in: "Time 09:30, ٠٩:٣٠", comparedWith: "Time 0930") == ["09:30", "٠٩:٣٠"])
    #expect(DraftReview.newNumbers(in: "Meet at 09:30.", comparedWith: "Write a reminder for 09:30.") == [])
    #expect(DraftReview.newNumbers(in: "See you soon!", comparedWith: "") == [])
}
