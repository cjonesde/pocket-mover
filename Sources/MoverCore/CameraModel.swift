import Foundation

public struct CameraModel: Equatable, Hashable, Sendable {
    public enum Family: Sendable {
        case pocket, action, nano, panorama
    }

    public let family: Family
    public let generation: Int
    public let variant: String?

    public init(_ family: Family, _ generation: Int = 1, variant: String? = nil) {
        self.family = family
        self.generation = generation
        self.variant = variant
    }

    public init?(reportedName: String) {
        let withoutSerial = reportedName.prefix { !"-:".contains($0) }
        let letters = String(withoutSerial).precomposedStringWithCompatibilityMapping.lowercased()
            .filter { $0.isLetter || $0.isNumber }
        if let match = letters.firstMatch(of: /(pocket|action|nano)(?:([2-9])(?!\d)(pro|p)?)?/) {
            let family: Family = switch match.output.1 {
            case "pocket": .pocket
            case "action": .action
            default: .nano
            }
            let variant: String? = switch match.output.3 {
            case "pro": "Pro"
            case "p": "P"
            default: nil
            }
            self.init(family, match.output.2.flatMap { Int($0) } ?? 1, variant: variant)
        } else if let match = letters.firstMatch(of: /osmo360(ii|2)?/) {
            self.init(.panorama, match.output.1 == nil ? 1 : 2)
        } else {
            return nil
        }
    }

    public var name: String {
        let number = generation == 1 ? "" : " \(generation)"
        switch family {
        case .pocket, .action:
            let brand = generation == 2 ? "DJI" : "Osmo"
            let suffix = variant.map { $0 == "Pro" ? " Pro" : $0 } ?? ""
            return "\(brand) \(family == .pocket ? "Pocket" : "Action")\(number)\(suffix)"
        case .nano:
            return "Osmo Nano\(number)"
        case .panorama:
            return "Osmo 360\(generation == 1 ? "" : " II")"
        }
    }
}
