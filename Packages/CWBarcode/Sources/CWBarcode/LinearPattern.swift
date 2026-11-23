// Kartka — CWBarcode. Pure Swift, no dependencies (ADR-007).
//
// Value integrity rule (ARCHITECTURE §6.3): encoders never change the value
// they are given. They do not trim, pad, uppercase or "fix" input; anything
// that is not exactly encodable is an error.

/// A 1D barcode as a row of equal-width modules. `true` is a dark bar.
/// The quiet zone is not included in `modules`; renderers must add
/// `quietZoneModules` light modules on each side.
public struct LinearPattern: Equatable, Sendable {
    public let modules: [Bool]
    public let quietZoneModules: Int

    public init(modules: [Bool], quietZoneModules: Int) {
        self.modules = modules
        self.quietZoneModules = quietZoneModules
    }

    /// "1" for a bar and "0" for a space; used by tests and debugging.
    public var bitString: String {
        String(modules.map { $0 ? Character("1") : Character("0") })
    }
}

public enum BarcodeError: Error, Equatable, Sendable {
    /// The value has a length this symbology cannot encode.
    case invalidLength(actual: Int)
    /// The value contains a character this symbology cannot encode.
    case invalidCharacter(Character)
    /// The last digit is not the GS1 check digit of the others.
    case wrongCheckDigit(expected: Int, actual: Int)
}

enum Digits {
    /// ASCII digits only. Other Unicode digits are rejected, not converted.
    static func parse(_ value: String) throws -> [Int] {
        var out: [Int] = []
        out.reserveCapacity(value.count)
        for character in value {
            guard let ascii = character.asciiValue, ascii >= 48, ascii <= 57 else {
                throw BarcodeError.invalidCharacter(character)
            }
            out.append(Int(ascii) - 48)
        }
        return out
    }
}

extension Array where Element == Bool {
    /// Appends a string of "0"/"1" modules.
    mutating func append(bits: String) {
        for character in bits { append(character == "1") }
    }

    /// Appends `count` modules of the same colour.
    mutating func append(bar: Bool, count: Int) {
        append(contentsOf: repeatElement(bar, count: count))
    }
}
