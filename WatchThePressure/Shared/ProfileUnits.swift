import Foundation

/// U.S. profile presentation; persistence remains centimetres and kilograms.
enum ProfileUnits {
    static func centimeters(feet: Int, inches: Double) -> Double {
        (Double(feet) * 12 + inches) * 2.54
    }

    static func kilograms(pounds: Double) -> Double { pounds * 0.45359237 }

    static func height(_ centimeters: Double) -> String {
        guard centimeters.isFinite, centimeters > 0, centimeters <= 300 else { return "Unavailable" }
        // Round total inches before splitting so 5 ft 12 in is never displayed.
        let totalInches = Int((centimeters / 2.54).rounded())
        return "\(totalInches / 12) ft \(totalInches % 12) in"
    }

    static func weight(_ kilograms: Double) -> String {
        guard kilograms.isFinite, kilograms > 0, kilograms <= 700 else { return "Unavailable" }
        return "\((kilograms / 0.45359237).formatted(.number.precision(.fractionLength(0...1)))) lb"
    }
}
