import CoreMedia
import Foundation

public enum StreamTime {
    public static func time(of place: TimeInterval) -> CMTime {
        CMTime(value: CMTimeValue((place * 1000).rounded()), timescale: 1000)
    }
}
