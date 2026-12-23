// Kartka — CWImportExport. Generic CSV for items (DATA_MODEL §9.2, version 1).
//
// CSV is the simple, lossy format for spreadsheets and for moving cards from
// other apps: one barcode per row, no history, no images. The lossless
// plaintext format is JSON (JSONExchange).

import CWDomain
import Foundation

public enum CSVColumn: String, CaseIterable, Sendable {
    case kind, organization
    case displayName = "display_name"
    case cardNumber = "card_number"
    case barcodeFormat = "barcode_format"
    case barcodeValue = "barcode_value"
    case category, tags, favorite, notes
    case expiresOn = "expires_on"
    case balance, currency, pin
    case promoCode = "promo_code"
    case couponTitle = "coupon_title"
    case memberName = "member_name"
    case membershipID = "membership_id"
    /// Points balance of a loyalty card (added 2026-12-23; last, so older files keep their column order).
    case points

    /// Matches a header cell: case-insensitive, spaces and hyphens count as underscores.
    public static func matching(header: String) -> CSVColumn? {
        let key = header.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .replacingOccurrences(of: " ", with: "_").replacingOccurrences(of: "-", with: "_")
        return CSVColumn(rawValue: key)
    }
}

public struct CSVImportRow: Equatable, Sendable {
    /// Row number in the file, counting the header row as 1.
    public var rowNumber: Int
    /// Nil when the row could not become an item at all.
    public var item: ImportedItem?
    /// Notes for the review screen (unknown format, bad date …), as codes the app can translate.
    public var details: [ImportProblem]
    /// English text of the notes, for logs and tests.
    public var problems: [String] { details.map(\.message) }

    public init(rowNumber: Int, item: ImportedItem? = nil, details: [ImportProblem]) {
        self.rowNumber = rowNumber
        self.item = item
        self.details = details
    }
}

public enum CSVItemsError: Error, Equatable, Sendable {
    case noHeaderRow
    /// The mapping has no `organization` column, so no row can become an item.
    case organizationColumnMissing
}

public enum CSVItems {
    public static let utf8BOM = "\u{FEFF}"

    // MARK: Export

    /// One row per item (items in Recently Deleted are skipped), starting with a
    /// byte-order mark so spreadsheets read it as UTF-8.
    ///
    /// Text columns are protected against spreadsheet formula injection (T-15).
    /// `card_number`, `barcode_value`, `pin`, `promo_code` and `membership_id`
    /// are codes, not prose: they are written exactly as stored and always
    /// quoted, because changing one character would make the code useless.
    /// A spreadsheet may therefore read such a value as a formula if it starts
    /// with `=`, `+`, `-` or `@`; the export screen must say so.
    public static func export(items: [WalletItem], labels: ItemLabels, includePIN: Bool = false) -> String {
        var rows: [[CSVField]] = [CSVColumn.allCases.map { CSVField($0.rawValue) }]
        for item in items where item.deletedAt == nil {
            var cells: [CSVColumn: CSVField] = [:]
            func set(_ column: CSVColumn, _ text: String?) {
                if let text { cells[column] = CSVField(text) }
            }
            set(.kind, ExchangeNames.kindName(item.kind))
            set(.organization, item.organization)
            set(.displayName, item.displayName)
            if let number = item.cardNumber { cells[.cardNumber] = .exact(number) }
            if let barcode = item.primaryBarcode, let payload = barcode.payloadString {
                set(.barcodeFormat, barcode.symbology.rawValue)
                cells[.barcodeValue] = .exact(payload)
            }
            set(.category, item.categoryID.flatMap { labels.categoryNames[$0] })
            set(.tags, item.tagIDs.compactMap { labels.tagNames[$0] }.joined(separator: ";"))
            set(.favorite, item.isFavorite ? "true" : "false")
            set(.notes, item.notes)
            set(.expiresOn, item.expiresOn?.description)
            if includePIN, let pin = item.pin { cells[.pin] = .exact(pin) }
            switch item.details {
            case .giftCard(let details):
                set(.balance, details.balance.map(DecimalText.format))
                set(.currency, details.currency)
            case .coupon(let details):
                set(.couponTitle, details.title)
                if let promoCode = details.promoCode { cells[.promoCode] = .exact(promoCode) }
            case .membership(let details):
                set(.memberName, details.memberName)
                if let membershipID = details.membershipID { cells[.membershipID] = .exact(membershipID) }
            case .loyaltyCard(let details):
                set(.points, details.pointsBalance.map(DecimalText.format))
            case .boardingPass:
                break
            }
            rows.append(CSVColumn.allCases.map { cells[$0] ?? CSVField("") })
        }
        return utf8BOM + CSV.write(fields: rows)
    }

    // MARK: Import

    /// Suggests a mapping from the header row: column index → known column.
    /// Unknown headers are left out, for the user to map by hand.
    public static func suggestedMapping(header: [String]) -> [Int: CSVColumn] {
        var mapping: [Int: CSVColumn] = [:]
        for (index, name) in header.enumerated() {
            if let column = CSVColumn.matching(header: name), !mapping.values.contains(column) {
                mapping[index] = column
            }
        }
        return mapping
    }

    /// Turns parsed rows into items for review. The first row is the header and
    /// is not imported. Nothing is saved, merged or overwritten here.
    public static func items(from rows: [[String]], mapping: [Int: CSVColumn]? = nil, now: Date, today: LocalDate,
                             makeID: () -> UUID = { UUID() }) throws -> [CSVImportRow] {
        guard let header = rows.first else { throw CSVItemsError.noHeaderRow }
        let mapping = mapping ?? suggestedMapping(header: header)
        guard mapping.values.contains(.organization) else { throw CSVItemsError.organizationColumnMissing }

        var out: [CSVImportRow] = []
        for (offset, row) in rows.dropFirst().enumerated() {
            let rowNumber = offset + 2
            // A completely empty line is not a card.
            if row.allSatisfy({ $0.isEmpty }) { continue }
            var values: [CSVColumn: String] = [:]
            // In index order, so the result does not depend on dictionary order;
            // if two indices name the same column, the leftmost filled one wins.
            for (index, column) in mapping.sorted(by: { $0.key < $1.key })
            where index >= 0 && index < row.count && !row[index].isEmpty && values[column] == nil {
                values[column] = row[index]
            }
            out.append(importRow(values, rowNumber: rowNumber, now: now, today: today, makeID: makeID))
        }
        return out
    }

    static func importRow(_ values: [CSVColumn: String], rowNumber: Int, now: Date, today: LocalDate, makeID: () -> UUID) -> CSVImportRow {
        var problems: [ImportProblem] = []
        guard let organization = values[.organization] else {
            return CSVImportRow(rowNumber: rowNumber, item: nil, details: [
                ImportProblem(.organizationMissing, field: "organization", message: "organization is empty")])
        }

        var kind = ItemKind.loyalty
        if let name = values[.kind] {
            if let parsed = ExchangeNames.kind(named: name), parsed != .boardingPass {
                kind = parsed
            } else {
                problems.append(ImportProblem(.kindUnknown, field: "kind", value: name,
                                              message: "unknown kind \"\(name)\"; imported as a loyalty card"))
            }
        }

        var barcodes: [Barcode] = []
        if let value = values[.barcodeValue] {
            if let format = values[.barcodeFormat] {
                if let barcode = ExchangeNames.barcode(formatName: format, value: value, id: makeID()) {
                    barcodes = [barcode]
                } else {
                    problems.append(ImportProblem(.symbologyUnknown, field: "barcode_format", value: format,
                                                  message: "unknown barcode format \"\(format)\"; the barcode was not imported"))
                }
            } else {
                problems.append(ImportProblem(.barcodeFormatMissing, field: "barcode_format",
                                              message: "barcode_value has no barcode_format; the barcode was not imported"))
            }
        }

        var expiresOn: LocalDate?
        if let text = values[.expiresOn] {
            expiresOn = LocalDate(iso: text)
            if expiresOn == nil {
                problems.append(ImportProblem(.notDate, field: "expires_on", value: text,
                                              message: "expires_on is not a date (YYYY-MM-DD); left empty"))
            }
        }

        let details: KindDetails
        switch kind {
        case .giftCard:
            var balance: Decimal?
            if let text = values[.balance] {
                balance = DecimalText.parse(text)
                if balance == nil {
                    problems.append(ImportProblem(.notDecimal, field: "balance", value: text,
                                                  message: "balance is not a plain decimal number; left empty"))
                }
            }
            details = .giftCard(GiftCardDetails(balance: balance, currency: values[.currency]))
        case .coupon:
            details = .coupon(CouponDetails(title: values[.couponTitle] ?? values[.displayName] ?? organization,
                                            promoCode: values[.promoCode]))
        case .membership:
            details = .membership(MembershipDetails(memberName: values[.memberName], membershipID: values[.membershipID]))
        case .loyalty, .boardingPass:
            var points: Decimal?
            if let text = values[.points] {
                points = DecimalText.parse(text)
                if points == nil {
                    problems.append(ImportProblem(.notDecimal, field: "points", value: text,
                                                  message: "points is not a plain decimal number; left empty"))
                }
            }
            details = .loyaltyCard(LoyaltyDetails(pointsBalance: points))
        }

        let tagNames = (values[.tags] ?? "").split(separator: ";")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let item = WalletItem(
            id: makeID(), organization: organization, displayName: values[.displayName], cardNumber: values[.cardNumber],
            barcodes: barcodes, notes: values[.notes], expiresOn: expiresOn, details: details, source: .importFile,
            pin: values[.pin], isFavorite: (values[.favorite] ?? "").lowercased() == "true", createdAt: now, updatedAt: now)
        let imported = ImportedItem(item: item, categoryName: values[.category], tagNames: tagNames,
                                    issues: ItemValidator.issues(in: item, today: today))
        return CSVImportRow(rowNumber: rowNumber, item: imported, details: problems)
    }
}
