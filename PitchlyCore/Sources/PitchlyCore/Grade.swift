import Foundation

public enum Grade {
    /// Mirrors the backend rubric letter bands (htc.v1).
    public static func letter(for overall: Int) -> String {
        switch overall {
        case 90...: "A"
        case 80...: "B"
        case 70...: "C"
        case 60...: "D"
        default: "F"
        }
    }
    public static func recentTrend(_ values: [Int], limit: Int) -> [Int] {
        Array(values.suffix(limit))
    }
}
