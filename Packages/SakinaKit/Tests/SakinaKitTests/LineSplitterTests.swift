import Foundation
import SakinaKit
import Testing

struct LineSplitterTests {
    private let titles = ["القاهرة", "Cairo", "🎵 عمّان"]

    @Test(arguments: 1...12)
    func keepsCharactersThatAreCutBetweenChunks(size: Int) {
        let bytes = Data(titles.map { $0 + "\n" }.joined().utf8)
        var splitter = LineSplitter()
        var lines: [String?] = []
        for start in stride(from: 0, to: bytes.count, by: size) {
            let chunk = bytes[start..<min(start + size, bytes.count)]
            lines += splitter.append(chunk).map { String(data: $0, encoding: .utf8) }
        }
        #expect(lines == titles)
    }

    @Test func givesEveryLineOfOneChunkAndKeepsTheRest() {
        var splitter = LineSplitter()
        #expect(splitter.append(Data("one\ntwo\nthr".utf8)) == [Data("one".utf8), Data("two".utf8)])
        #expect(splitter.append(Data("ee".utf8)).isEmpty)
        #expect(splitter.append(Data("\n".utf8)) == [Data("three".utf8)])
        #expect(splitter.append(Data("four\n".utf8)) == [Data("four".utf8)])
    }

    @Test func leavesOutEmptyLines() {
        var splitter = LineSplitter()
        #expect(splitter.append(Data()).isEmpty)
        #expect(splitter.append(Data("\n\none\n\n".utf8)) == [Data("one".utf8)])
    }
}
