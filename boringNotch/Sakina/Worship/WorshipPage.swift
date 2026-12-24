import Defaults
import Foundation

enum WorshipPage: String, CaseIterable, Defaults.Serializable {
    case times, day, adhkar, tasbeeh

    var title: String {
        switch self {
        case .times: String(localized: "Times")
        case .day: String(localized: "My day")
        case .adhkar: String(localized: "Adhkar")
        case .tasbeeh: String(localized: "Tasbeeh")
        }
    }

    var icon: String {
        switch self {
        case .times: "clock"
        case .day: "checklist"
        case .adhkar: "book"
        case .tasbeeh: "circle.hexagongrid"
        }
    }
}
