import SakinaKit
import Testing

struct QuranProgressTests {
    @Test func pageAfter604IsPageOne() {
        var progress = QuranProgress(pagesToday: 0, currentPage: 604)
        progress.add()
        #expect(progress.currentPage == 1)
        #expect(progress.pagesToday == 1)
    }

    @Test func undoGoesBackOnePageAndStopsAtZero() {
        var progress = QuranProgress(pagesToday: 1, currentPage: 1)
        progress.undo()
        #expect(progress.currentPage == 604)
        #expect(progress.pagesToday == 0)
        progress.undo()
        #expect(progress.currentPage == 604)
        #expect(progress.pagesToday == 0)
    }

    @Test(arguments: [(-3, 0, 0, 1), (-1, -20, 0, 1), (7, 605, 7, 604), (2, 300, 2, 300)])
    func holdsOnlyValidValues(pagesToday: Int, currentPage: Int, expectedToday: Int, expectedPage: Int) {
        let progress = QuranProgress(pagesToday: pagesToday, currentPage: currentPage)
        #expect(progress.pagesToday == expectedToday)
        #expect(progress.currentPage == expectedPage)
    }
}
