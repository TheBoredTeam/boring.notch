import Foundation
import SakinaKit

extension PrayerTimeText {
    func progress(_ value: Int, of total: Int) -> String {
        String(localized: "\(number(value)) of \(number(total))")
    }
}
