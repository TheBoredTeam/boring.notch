public struct TasbeehChoice: Equatable, Sendable {
    public var phrase: String
    public var target: TasbeehTarget

    public init(savedPhrase: String, target: TasbeehTarget) {
        let phrases = AdhkarLibrary.tasbeehPhrases
        phrase = phrases.contains(savedPhrase) ? savedPhrase : phrases.first ?? ""
        self.target = target
    }
}

extension WorshipStore {
    public func tasbeeh(on day: WorshipDay, target: TasbeehTarget) -> Tasbeeh {
        var tasbeeh = summary(of: day).tasbeeh
        if tasbeeh.target != target {
            tasbeeh.reset()
            tasbeeh.target = target
        }
        return tasbeeh
    }

    public func changeTasbeeh(on day: WorshipDay, target: TasbeehTarget, _ change: (inout Tasbeeh) -> Void) {
        var tasbeeh = tasbeeh(on: day, target: target)
        change(&tasbeeh)
        guard tasbeeh != summary(of: day).tasbeeh else { return }
        setTasbeeh(tasbeeh, on: day)
    }

    public func chooseTasbeeh(_ new: TasbeehChoice, over old: TasbeehChoice, on day: WorshipDay) -> Bool {
        guard new != old, canRead(day) else { return false }
        changeTasbeeh(on: day, target: new.target) { $0.reset() }
        return true
    }
}
