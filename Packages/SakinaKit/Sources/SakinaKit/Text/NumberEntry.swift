import Foundation

public struct NumberEntry: Sendable {
    public private(set) var value: Int
    public var text: String

    private static let thousandsSeparators: Set<Character> = [",", "٬"]

    private var shownText: String
    private let range: ClosedRange<Int>
    private let format: PrayerTimeText

    public init(_ value: Int, in range: ClosedRange<Int>, format: PrayerTimeText) {
        self.range = range
        self.format = format
        self.value = range.nearest(to: value)
        text = format.number(self.value)
        shownText = text
    }

    @discardableResult
    public mutating func commit() -> Bool {
        let old = value
        replace(with: isUntouched ? value : typedNumber ?? value)
        return value != old
    }

    public mutating func step(by amount: Int) {
        commit()
        replace(with: value + amount)
    }

    public mutating func show(_ newValue: Int) {
        if isUntouched {
            replace(with: newValue)
        } else {
            value = range.nearest(to: newValue)
        }
    }

    private var isUntouched: Bool {
        text == shownText
    }

    private mutating func replace(with newValue: Int) {
        value = range.nearest(to: newValue)
        text = format.number(value)
        shownText = text
    }

    private var typedNumber: Int? {
        var characters = text.unicodeScalars
            .filter { !$0.properties.isWhitespace && $0.properties.generalCategory != .format }
            .map(Character.init)[...]
        let isNegative = characters.first == "-"
        if isNegative { characters.removeFirst() }
        var number = 0
        var followsDigit = false
        for character in characters {
            if followsDigit, Self.thousandsSeparators.contains(character) {
                followsDigit = false
                continue
            }
            guard character.unicodeScalars.allSatisfy({ $0.properties.generalCategory == .decimalNumber }),
                  let digit = character.wholeNumberValue
            else { return nil }
            number = min(number * 10 + digit, range.upperBound)
            followsDigit = true
        }
        guard followsDigit else { return nil }
        return isNegative ? -number : number
    }
}

private extension ClosedRange<Int> {
    func nearest(to value: Int) -> Int {
        Swift.min(Swift.max(value, lowerBound), upperBound)
    }
}
