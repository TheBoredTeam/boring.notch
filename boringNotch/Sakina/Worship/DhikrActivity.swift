import SakinaKit
import SwiftUI

@MainActor
final class DhikrActivity: NotchActivityContent {
    let id = NotchActivityID.dhikr

    func row(in context: NotchContext) -> AnyView? {
        DhikrReminder.shared.current.map { AnyView(DhikrReminderView(phrase: $0.text)) }
    }

    func shown() {
        DhikrReminder.shared.didShow()
    }

    func ended(_ reason: NotchEndReason) {
        DhikrReminder.shared.didEnd()
    }
}
