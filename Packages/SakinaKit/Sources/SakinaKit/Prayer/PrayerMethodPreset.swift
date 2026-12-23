import Adhan

public enum PrayerMethodPreset: String, CaseIterable, Codable, Sendable {
    case egypt, saudi, kuwait, qatar, uae, jordan, algeria, turkey, muslimWorldLeague

    public static func forCountry(_ isoCode: String?) -> PrayerMethodPreset {
        switch isoCode?.uppercased() {
        case "EG": .egypt
        case "SA": .saudi
        case "KW": .kuwait
        case "QA": .qatar
        case "AE": .uae
        case "JO": .jordan
        case "DZ": .algeria
        case "TR": .turkey
        default: .muslimWorldLeague
        }
    }

    var parameters: CalculationParameters {
        switch self {
        case .egypt: Self.adjusted(CalculationMethod.egyptian.params, by: PrayerAdjustments(dhuhr: -1))
        case .saudi: Self.adjusted(
            CalculationMethod.ummAlQura.params,
            by: PrayerAdjustments(sunrise: -1),
            rounding: .up
        )
        case .kuwait: CalculationMethod.kuwait.params
        case .qatar: Self.adjusted(
            CalculationMethod.qatar.params,
            by: PrayerAdjustments(fajr: -1, dhuhr: 1, asr: 1, maghrib: 2, isha: 2)
        )
        case .uae: Self.adjusted(CalculationMethod.dubai.params, by: PrayerAdjustments(asr: -2))
        case .jordan: Self.adjusted(
            Self.custom(fajrAngle: 18, ishaAngle: 18),
            by: PrayerAdjustments(sunrise: -7, maghrib: 7)
        )
        case .algeria: Self.adjusted(
            Self.custom(fajrAngle: 18, ishaAngle: 17),
            by: PrayerAdjustments(maghrib: 3),
            rounding: .up
        )
        case .turkey: CalculationMethod.turkey.params
        case .muslimWorldLeague: CalculationMethod.muslimWorldLeague.params
        }
    }

    var ramadanParameters: CalculationParameters {
        var parameters = parameters
        switch self {
        case .saudi:
            parameters.ishaInterval += 30
        case .qatar:
            parameters.adjustments.maghrib += 1
            parameters.adjustments.isha += 1
        default:
            break
        }
        return parameters
    }

    func fajrRounding(inMonth month: Int?) -> Rounding {
        guard self == .saudi, let month, (7...10).contains(month) else { return .nearest }
        return .up
    }

    private static func adjusted(
        _ parameters: CalculationParameters,
        by adjustments: PrayerAdjustments,
        rounding: Rounding = .nearest
    ) -> CalculationParameters {
        var parameters = parameters
        parameters.adjustments = adjustments
        parameters.rounding = rounding
        return parameters
    }

    private static func custom(fajrAngle: Double, ishaAngle: Double) -> CalculationParameters {
        var parameters = CalculationMethod.other.params
        parameters.fajrAngle = fajrAngle
        parameters.ishaAngle = ishaAngle
        return parameters
    }
}
