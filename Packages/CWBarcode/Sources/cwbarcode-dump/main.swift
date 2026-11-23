// Kartka — cwbarcode-dump. Test tool, not part of the app.
//
// Writes a set of test barcodes as plain PBM images plus a manifest that says
// what an independent decoder (zbar's `zbarimg`) must report for each file.
// CI runs zbarimg on every image and compares. Usage: cwbarcode-dump <out-dir>

import CWBarcode
import Foundation

struct Sample {
    let file: String
    /// Exactly what `zbarimg -q` must print for this image.
    let expected: String
    let pattern: LinearPattern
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
    // ITF: all ten digits in both the bar and the space position.
    for value in ["10012345678902", "01234567899876543210", "0000000000", "9988776655"] {
        out.append(Sample(file: "itf-\(value).pbm", expected: "I2/5:\(value)", pattern: try ITF.encode(value)))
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
        manifest += "\(sample.file)\t\(sample.expected)\n"
    }
    try manifest.write(to: directory.appendingPathComponent("manifest.tsv"), atomically: true, encoding: .utf8)
    print("wrote \(try samples().count) samples to \(directory.path)")
} catch {
    FileHandle.standardError.write(Data("error: \(error)\n".utf8))
    exit(1)
}
