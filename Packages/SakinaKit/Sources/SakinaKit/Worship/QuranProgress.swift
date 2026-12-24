public struct QuranProgress: Equatable, Sendable {
    public private(set) var pagesToday: Int
    public private(set) var currentPage: Int

    public init(pagesToday: Int, currentPage: Int) {
        self.pagesToday = max(pagesToday, 0)
        self.currentPage = min(max(currentPage, 1), QuranPages.count)
    }

    public mutating func add() {
        pagesToday += 1
        currentPage = currentPage % QuranPages.count + 1
    }

    public mutating func undo() {
        guard pagesToday > 0 else { return }
        pagesToday -= 1
        currentPage = currentPage > 1 ? currentPage - 1 : QuranPages.count
    }
}
