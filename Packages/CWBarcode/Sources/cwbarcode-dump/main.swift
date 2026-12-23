// Kartka — cwbarcode-dump. Test tool, not part of the app.
//
// Writes a set of test barcodes as plain PBM images plus a manifest that says
// what two independent decoders (zbar's `zbarimg` and zxing-cpp's
// `ZXingReader`) must report for each file. CI runs both on every image and
// compares. Usage: cwbarcode-dump <out-dir>
//
// Manifest columns, tab-separated: file, zbar output, ZXing "Format:bytes"
// ("-" = not compared), "zbar" or "skip".

import CWBarcode
import Foundation

struct Sample {
    let file: String
    /// Exactly what `zbarimg -q` must print for this image.
    let expected: String
    let pattern: LinearPattern
    /// What ZXingReader must report, when it differs from the usual rule.
    var zxing: String? = nil
}

func pbm(_ pattern: LinearPattern, scale: Int = 3, height: Int = 90) -> String {
    var row: [Character] = []
    let quiet = [Character](repeating: "0", count: pattern.quietZoneModules * scale)
    row.append(contentsOf: quiet)
    for module in pattern.modules {
        row.append(contentsOf: [Character](repeating: module ? "1" : "0", count: scale))
    }
    row.append(contentsOf: quiet)
    // Plain PBM: whitespace between pixels is optional; keep lines short.
    var line = ""
    var column = 0
    for pixel in row {
        line.append(pixel)
        column += 1
        if column % 64 == 0 { line.append("\n") }
    }
    line.append("\n")
    let blank = String(repeating: "0", count: row.count)
    var blankLine = ""
    column = 0
    for pixel in blank {
        blankLine.append(pixel)
        column += 1
        if column % 64 == 0 { blankLine.append("\n") }
    }
    blankLine.append("\n")
    var out = "P1\n\(row.count) \(height + 20)\n"
    for _ in 0..<10 { out += blankLine }
    for _ in 0..<height { out += line }
    for _ in 0..<10 { out += blankLine }
    return out
}

/// What ZXingReader must report for a sample, derived from the zbar form.
/// The two decoders name things differently: ZXing reports an EAN-13 with a
/// leading zero as 12-digit UPC-A, and reads Code 39 pairs such as "$E" as
/// Full ASCII, so samples with $ / + % are not compared there.
func zxingExpectation(_ expected: String) -> String {
    guard let colon = expected.firstIndex(of: ":") else { return "-" }
    let kind = String(expected[..<colon]), value = String(expected[expected.index(after: colon)...])
    switch kind {
    case "EAN-13": return value.hasPrefix("0") ? "UPC-A:" + value.dropFirst() : "EAN-13:" + value
    case "EAN-8": return "EAN-8:" + value
    case "CODE-39": return value.contains(where: { "$/+%".contains($0) }) ? "-" : "Code39:" + value
    case "I2/5": return "ITF:" + value
    case "CODE-128": return "Code128:" + value
    case "UPC-E": return "UPC-E:" + value
    case "Codabar": return "Codabar:" + value
    default: return "-"
    }
}

func samples() throws -> [Sample] {
    var out: [Sample] = []
    // EAN-13: every first digit 0–9, so all ten parity rows are exercised.
    let ean13 = ["0000000000000", "1234567890128", "2109876543210", "3001234567892", "4006381333931",
                 "5901234123457", "6001234567899", "7501234567893", "8001234567897", "9780143007234"]
    for value in ean13 {
        out.append(Sample(file: "ean13-\(value).pbm", expected: "EAN-13:\(value)", pattern: try EAN13.encode(value)))
    }
    // UPC-A: zbar reports it as EAN-13 with a leading zero, as iOS does (SPEC FR-041).
    for value in ["036000291452", "012345678905"] {
        out.append(Sample(file: "upca-\(value).pbm", expected: "EAN-13:0\(value)", pattern: try UPCA.encode(value)))
    }
    for value in ["73513537", "12345670", "00000000"] {
        out.append(Sample(file: "ean8-\(value).pbm", expected: "EAN-8:\(value)", pattern: try EAN8.encode(value)))
    }
    // Code 39: all 43 characters across the samples.
    let code39 = ["0123456789", "ABCDEFGHIJKLM", "NOPQRSTUVWXYZ", "A-B.C D$E/F+G%H", "CARD-0012"]
    for (index, value) in code39.enumerated() {
        out.append(Sample(file: "code39-\(index).pbm", expected: "CODE-39:\(value)", pattern: try Code39.encode(value)))
    }
    // Code 39 Full ASCII: every ASCII character except NUL, tab, LF and CR,
    // which the line-based manifest and the shell comparison cannot carry
    // (their pairs are covered by the unit tests). zbar reports the plain
    // Code 39 text that was drawn; ZXing reads the pairs back as characters.
    let full = (1...127).filter { ![9, 10, 13].contains($0) }.map { UInt8($0) }
    var block = 0
    for start in stride(from: 0, to: full.count, by: 16) {
        let value = String(String.UnicodeScalarView(full[start..<min(start + 16, full.count)].map { Unicode.Scalar($0) }))
        out.append(Sample(file: "code39full-\(block).pbm", expected: "CODE-39:\(try Code39.fullASCIIExpansion(value))",
                          pattern: try Code39.encodeFullASCII(value), zxing: "Code39:\(value)"))
        block += 1
    }
    // Mod 43: the check character is part of the value. "CODE39" + "W" is the
    // example worked by hand in the unit tests.
    out.append(Sample(file: "code39mod43.pbm", expected: "CODE-39:CODE39W", pattern: try Code39.encode("CODE39W")))
    // ITF: all ten digits in both the bar and the space position.
    for value in ["10012345678902", "01234567899876543210", "0000000000", "9988776655"] {
        out.append(Sample(file: "itf-\(value).pbm", expected: "I2/5:\(value)", pattern: try ITF.encode(value)))
    }
    // Code 128, set C: every digit pair 00–99, so character values 0–99 are all drawn.
    for block in 0..<4 {
        var value = ""
        for pair in (block * 25)..<(block * 25 + 25) { value += pair < 10 ? "0\(pair)" : "\(pair)" }
        out.append(Sample(file: "code128-c\(block).pbm", expected: "CODE-128:\(value)", pattern: try Code128.encode(value)))
    }
    // Set B: every character from space to DEL (32–127).
    for block in 0..<4 {
        let value = String(String.UnicodeScalarView((0..<24).map { Unicode.Scalar(UInt8(32 + block * 24 + $0)) }))
        out.append(Sample(file: "code128-b\(block).pbm", expected: "CODE-128:\(value)", pattern: try Code128.encode(value)))
    }
    // Set A (control characters), shift, and every change of set.
    let code128Mixed = ["A\u{1D}B", "ab\u{1D}cd", "\u{01}\u{02}abc", "abc\u{01}\u{02}\u{03}", "CARD12345678X", "1234567", "X1Y22Z333"]
    for (index, value) in code128Mixed.enumerated() {
        out.append(Sample(file: "code128-m\(index).pbm", expected: "CODE-128:\(value)", pattern: try Code128.encode(value)))
    }
    // GS1-128: zbar reports the FNC1 separator as ASCII GS and drops the leading FNC1.
    for (index, value) in ["0109501101530003", "010950110153000317270101", "10ABC123\u{1D}2112345", "2112345\u{1D}10AB"].enumerated() {
        out.append(Sample(file: "gs1128-\(index).pbm", expected: "CODE-128:\(value)", pattern: try Code128.encodeGS1(value)))
    }
    // UPC-E: all ten check digits in both number systems (20 parity rows).
    // zbar reports the 8 digits as given, but reads number system 0 only
    // (it takes a symbol that starts with a set A digit for half an EAN-13),
    // so number system 1 is checked by ZXing alone.
    var upceSeen = Set<String>()
    for numberSystem in 0...1 {
        var six = 0
        while upceSeen.count < (numberSystem + 1) * 10 {
            let body = String(repeating: "0", count: 6 - String(six).count) + String(six)
            for check in 0...9 {
                let value = "\(numberSystem)\(body)\(check)"
                guard let pattern = try? UPCE.encode(value), upceSeen.insert("\(numberSystem)\(check)").inserted else { continue }
                out.append(Sample(file: "upce-\(value).pbm", expected: "UPC-E:\(value)", pattern: pattern))
            }
            six += 7919
        }
    }
    // Codabar: all 16 data characters and all four start/stop letters.
    for value in ["A0123456789B", "C-$:/.+D", "B1234-5678A", "D00.12+3C"] {
        out.append(Sample(file: "codabar-\(out.count).pbm", expected: "Codabar:\(value)", pattern: try Codabar.encode(value)))
    }
    return out
}

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: cwbarcode-dump <out-dir>\n".utf8))
    exit(2)
}
let directory = URL(fileURLWithPath: arguments[1], isDirectory: true)
do {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var manifest = ""
    for sample in try samples() {
        try pbm(sample.pattern).write(to: directory.appendingPathComponent(sample.file), atomically: true, encoding: .ascii)
        let zbar = sample.file.hasPrefix("upce-1") ? "skip" : "zbar"
        manifest += "\(sample.file)\t\(sample.expected)\t\(sample.zxing ?? zxingExpectation(sample.expected))\t\(zbar)\n"
    }
    try manifest.write(to: directory.appendingPathComponent("manifest.tsv"), atomically: true, encoding: .utf8)
    print("wrote \(try samples().count) samples to \(directory.path)")
} catch {
    FileHandle.standardError.write(Data("error: \(error)\n".utf8))
    exit(1)
}
