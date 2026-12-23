import Adhan
import Foundation

struct DiyanetSolver {
    private static let highestLatitude = 48.0
    private static let horizonAngle = 50.0 / 60
    private static let methodAdjustments: [SakinaPrayer: Int] = [
        .sunrise: -7, .dhuhr: 5, .asr: 4, .maghrib: 7,
    ]

    private let midnight: Date
    private let latitude: Double
    private let declination: Double
    private let noon: Double

    init(midnightUTC: Date, latitude: Double, longitude: Double) {
        let julianDay = midnightUTC.timeIntervalSince1970 / 86400 + 2_440_587.5
        let century = (julianDay - 2_451_545) / 36525
        let meanLongitude = 280.4664567 + 36000.76983 * century
        let anomaly = Self.radians(357.52911 + 35999.05029 * century)
        let node = Self.radians(125.04 - 1934.136 * century)
        let center = (1.914602 - 0.004817 * century) * sin(anomaly)
            + 0.019993 * sin(2 * anomaly)
            + 0.000289 * sin(3 * anomaly)
        let nutation = -0.00478 * sin(node)
        let apparentLongitude = Self.radians(meanLongitude + center - 0.00569 + nutation)
        let obliquity = Self.radians(23.439291 - 0.0130042 * century + 0.00256 * cos(node))
        let rightAscension = Self.degrees(
            atan2(cos(obliquity) * sin(apparentLongitude), cos(apparentLongitude))
        )
        let equationOfTime = 4 * remainder(
            meanLongitude - 0.0057183 + nutation * cos(obliquity) - rightAscension, 360
        )

        midnight = midnightUTC
        self.latitude = Self.radians(latitude)
        declination = asin(sin(obliquity) * sin(apparentLongitude))
        noon = 720 - 4 * longitude - equationOfTime
    }

    func times(parameters: CalculationParameters, offsetsMinutes: [SakinaPrayer: Int]) -> [SakinaPrayer: Date]? {
        guard let minutes = minutes(parameters: parameters) else { return nil }
        return Dictionary(uniqueKeysWithValues: minutes.map { prayer, minute in
            let adjustment = Self.methodAdjustments[prayer, default: 0] + offsetsMinutes[prayer, default: 0]
            return (prayer, midnight.addingTimeInterval((minute.rounded() + Double(adjustment)) * 60))
        })
    }

    private func minutes(parameters: CalculationParameters) -> [SakinaPrayer: Double]? {
        let shadowLength: Double = parameters.madhab == .hanafi ? 2 : 1
        let asrAltitude = atan(1 / (shadowLength + tan(abs(latitude - declination))))

        guard
            abs(latitude) <= Self.radians(Self.highestLatitude),
            let horizon = minutesFromNoon(toAltitude: Self.radians(-Self.horizonAngle)),
            let fajr = minutesFromNoon(toAltitude: Self.radians(-parameters.fajrAngle)),
            let isha = minutesFromNoon(toAltitude: Self.radians(-parameters.ishaAngle)),
            let asr = minutesFromNoon(toAltitude: asrAltitude)
        else { return nil }

        return [
            .fajr: noon - fajr,
            .sunrise: noon - horizon,
            .dhuhr: noon,
            .asr: noon + asr,
            .maghrib: noon + horizon,
            .isha: noon + isha,
        ]
    }

    private func minutesFromNoon(toAltitude altitude: Double) -> Double? {
        let cosine = (sin(altitude) - sin(latitude) * sin(declination)) / (cos(latitude) * cos(declination))
        guard abs(cosine) <= 1 else { return nil }
        return 4 * Self.degrees(acos(cosine))
    }

    private static func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }
    private static func degrees(_ radians: Double) -> Double { radians * 180 / .pi }
}
