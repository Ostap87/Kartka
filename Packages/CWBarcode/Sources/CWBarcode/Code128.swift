// Kartka — CWBarcode. Code 128 (ISO/IEC 15417) and GS1-128.
//
// Needed in-house because Core Image's Code 128 generator cannot emit FNC1,
// which GS1-128 requires (ARCHITECTURE F-06).
//
// Each symbol character is 11 modules: three bars and three spaces, written
// below as six widths (bar, space, bar, space, bar, space). The stop character
// has a seventh element and is 13 modules. Character values 0–102 mean
// different things in code sets A, B and C; 103–105 are the start characters.
//
// The value is encoded exactly: ASCII 0–127 only, nothing trimmed or changed.
// Characters above 127 (FNC4 / ISO 8859-1) are not supported and are an error.

public enum Code128 {
    static let quietZone = 10

    /// Element widths for character values 0–105; index 106 is the stop character.
    static let patterns: [String] = [
        "212222", "222122", "222221", "121223", "121322", "131222", "122213", "122312", "132212", "221213",
        "221312", "231212", "112232", "122132", "122231", "113222", "123122", "123221", "223211", "221132",
        "221231", "213212", "223112", "312131", "311222", "321122", "321221", "312212", "322112", "322211",
        "212123", "212321", "232121", "111323", "131123", "131321", "112313", "132113", "132311", "211313",
        "231113", "231311", "112133", "112331", "132131", "113123", "113321", "133121", "313121", "211331",
        "231131", "213113", "213311", "213131", "311123", "311321", "331121", "312113", "312311", "332111",
        "314111", "221411", "431111", "111224", "111422", "121124", "121421", "141122", "141221", "112214",
        "112412", "122114", "122411", "142112", "142211", "241211", "221114", "413111", "241112", "134111",
        "111242", "121142", "121241", "114212", "124112", "124211", "411212", "421112", "421211", "212141",
        "214121", "412121", "111143", "111341", "131141", "114113", "114311", "411113", "411311", "113141",
        "114131", "311141", "411131", "211412", "211214", "211232", "2331112"
    ]

    static let shift = 98, codeC = 99, codeB = 100, codeA = 101, fnc1 = 102
    static let startA = 103, stop = 106

    enum CodeSet: Int, CaseIterable { case a = 0, b = 1, c = 2 }

    /// One input unit: an ASCII character, or FNC1.
    enum Unit: Equatable {
        case ascii(UInt8)
        case fnc1
    }

    /// The value of `unit` in code set A or B; nil when that set cannot encode it.
    static func value(of unit: Unit, in set: CodeSet) -> Int? {
        switch (unit, set) {
        case (.fnc1, _): return fnc1
        case (.ascii(let c), .a): return c < 32 ? Int(c) + 64 : (c < 96 ? Int(c) - 32 : nil)
        case (.ascii(let c), .b): return c >= 32 && c < 128 ? Int(c) - 32 : nil
        case (.ascii, .c): return nil
        }
    }

    static func isDigit(_ unit: Unit) -> Bool {
        if case .ascii(let c) = unit { return c >= 48 && c <= 57 }
        return false
    }

    /// Plain Code 128. Every character must be ASCII (0–127).
    public static func encode(_ value: String) throws -> LinearPattern {
        pattern(for: try symbolValues(units(of: value, gs1: false)))
    }

    /// GS1-128: FNC1 follows the start character, and each ASCII GS (0x1D) in
    /// `value` is drawn as the FNC1 separator that ends a variable-length
    /// element. This is the form in which scanners report GS1-128 data, so a
    /// scanned value is redrawn without change. Brackets are not interpreted.
    public static func encodeGS1(_ value: String) throws -> LinearPattern {
        pattern(for: try symbolValues([.fnc1] + units(of: value, gs1: true)))
    }

    static func units(of value: String, gs1: Bool) throws -> [Unit] {
        guard !value.isEmpty else { throw BarcodeError.invalidLength(actual: 0) }
        var out: [Unit] = []
        for scalar in value.unicodeScalars {
            guard scalar.isASCII else { throw BarcodeError.invalidCharacter(Character(scalar)) }
            let byte = UInt8(scalar.value)
            out.append(gs1 && byte == 0x1D ? .fnc1 : .ascii(byte))
        }
        return out
    }

    /// The shortest sequence of character values (start character first, no
    /// check character, no stop) that encodes `units`. When two sequences are
    /// equally short, set C is preferred, then B, then A, so the result is
    /// the same on every run.
    static func symbolValues(_ units: [Unit]) throws -> [Int] {
        let n = units.count
        let unreachable = Int.max / 4
        // direct[i][s]: fewest characters for units[i...] when set s is current
        // and the next character is not a set change. best[i][s] also allows
        // one set change first.
        var direct = [[Int]](repeating: [0, 0, 0], count: n + 1)
        var best = [[Int]](repeating: [0, 0, 0], count: n + 1)
        let preference: [CodeSet] = [.c, .b, .a]
        var i = n - 1
        while i >= 0 {
            let unit = units[i]
            for set in CodeSet.allCases {
                var cost = unreachable
                switch set {
                case .c:
                    if unit == .fnc1 {
                        cost = 1 + best[i + 1][set.rawValue]
                    } else if i + 1 < n, isDigit(unit), isDigit(units[i + 1]) {
                        cost = 1 + best[i + 2][set.rawValue]
                    }
                case .a, .b:
                    let other: CodeSet = set == .a ? .b : .a
                    if value(of: unit, in: set) != nil {
                        cost = 1 + best[i + 1][set.rawValue]
                    } else if value(of: unit, in: other) != nil {
                        cost = 2 + best[i + 1][set.rawValue]        // shift, then the character
                    }
                }
                direct[i][set.rawValue] = cost
            }
            for set in CodeSet.allCases {
                var cost = direct[i][set.rawValue]
                for other in CodeSet.allCases where other != set {
                    cost = min(cost, 1 + direct[i][other.rawValue])
                }
                best[i][set.rawValue] = cost
            }
            i -= 1
        }

        guard var current = preference.min(by: { direct[0][$0.rawValue] < direct[0][$1.rawValue] }),
              direct[0][current.rawValue] < unreachable else {
            // Not reachable for ASCII input: sets A and B together cover 0–127.
            throw BarcodeError.invalidLength(actual: n)
        }
        var out = [startA + current.rawValue]
        var position = 0
        while position < n {
            if direct[position][current.rawValue] != best[position][current.rawValue] {
                // A set change is shorter here; take the preferred of the cheapest.
                let target = preference.filter { $0 != current }
                    .min(by: { direct[position][$0.rawValue] < direct[position][$1.rawValue] })!
                out.append(target == .a ? codeA : (target == .b ? codeB : codeC))
                current = target
            }
            let unit = units[position]
            switch current {
            case .c:
                if unit == .fnc1 {
                    out.append(fnc1)
                    position += 1
                } else if case .ascii(let high) = unit, case .ascii(let low) = units[position + 1] {
                    out.append((Int(high) - 48) * 10 + Int(low) - 48)
                    position += 2
                }
            case .a, .b:
                if let symbol = value(of: unit, in: current) {
                    out.append(symbol)
                } else {
                    out.append(shift)
                    out.append(value(of: unit, in: current == .a ? .b : .a)!)
                }
                position += 1
            }
        }
        return out
    }

    /// The check character: start value plus each following value times its
    /// position (1, 2, 3, …), modulo 103.
    static func checkValue(_ values: [Int]) -> Int {
        var sum = values[0]
        for (index, value) in values.enumerated().dropFirst() { sum += index * value }
        return sum % 103
    }

    static func pattern(for values: [Int]) -> LinearPattern {
        var modules: [Bool] = []
        modules.reserveCapacity(values.count * 11 + 24)
        for value in values + [checkValue(values), stop] {
            var bar = true
            for width in patterns[value].utf8 {
                modules.append(bar: bar, count: Int(width) - 48)
                bar.toggle()
            }
        }
        return LinearPattern(modules: modules, quietZoneModules: quietZone)
    }
}
