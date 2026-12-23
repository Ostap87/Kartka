// Kartka — CWImportExport. Generic JSON export and import (DATA_MODEL §9.1,
// format "kartka-export", version 1).
//
// The file is PLAINTEXT. The caller is responsible for the warning and the
// device authentication that SPEC requires before a plaintext export.
// Card numbers, barcode payloads and money are strings, so leading zeros and
// exact decimals survive. Images and passes are not part of this format.

import CWDomain
import Foundation

public enum JSONExchangeError: Error, Equatable, Sendable {
    case tooLarge(limit: Int)
    case notJSON
    case wrongFormat
    case unsupportedVersion(Int)
    case tooManyItems(limit: Int)
}

public struct JSONExportOptions: Sendable {
    /// PINs are left out unless the user explicitly opts in (FR-097).
    public var includePIN: Bool
    public var appVersion: String
    public var exportedAt: Date

    public init(includePIN: Bool = false, appVersion: String, exportedAt: Date) {
        self.includePIN = includePIN
        self.appVersion = appVersion
        self.exportedAt = exportedAt
    }
}

public struct JSONImportResult: Equatable, Sendable {
    public var items: [ImportedItem]
    /// Entries that could not be read at all: position in the file and the reason.
    public var rejected: [RejectedEntry]

    public struct RejectedEntry: Equatable, Sendable {
        public var index: Int
        /// What is wrong, as a code the app can translate.
        public var problem: ImportProblem
        /// English text of the problem, for logs and tests.
        public var reason: String { problem.message }

        public init(index: Int, problem: ImportProblem) {
            self.index = index
            self.problem = problem
        }
    }

    /// Receipts listed in the file. They are not imported: a receipt is its
    /// photo (SPEC FR-154), and this format carries no images. The import
    /// screen says how many were left out and that a backup restores them.
    public var receiptsNotImported: Int

    public init(items: [ImportedItem], rejected: [RejectedEntry], receiptsNotImported: Int = 0) {
        self.items = items
        self.rejected = rejected
        self.receiptsNotImported = receiptsNotImported
    }
}

public enum JSONExchange {
    public static let formatName = "kartka-export"
    public static let formatVersion = 1
    /// The whole file is parsed into memory before any other check, so the
    /// limit is kept well below the general 50 MB import limit (FR-098).
    public static let maximumBytes = 10 * 1024 * 1024
    public static let maximumItems = 10_000

    // MARK: Export

    /// Items in Recently Deleted are not exported. Output keys are sorted, so
    /// the same input always gives the same file.
    ///
    /// Receipts are written as their typed fields only (no images), under
    /// `receipts`; the key is left out when there are none. They are a record
    /// for the user's own use: `parse` does not turn them back into receipts.
    public static func export(items: [WalletItem], receipts: [Receipt] = [], labels: ItemLabels,
                              options: JSONExportOptions) throws -> Data {
        let exported = items.filter { $0.deletedAt == nil }.map { object(for: $0, labels: labels, includePIN: options.includePIN) }
        let exportedReceipts = receipts.filter { $0.deletedAt == nil }.map { object(for: $0, labels: labels) }
        var root: [String: Any] = [
            "format": formatName,
            "version": formatVersion,
            "exportedAt": ExchangeNames.instantText(options.exportedAt),
            "app": ["name": "Kartka", "version": options.appVersion],
            "items": exported
        ]
        if !exportedReceipts.isEmpty { root["receipts"] = exportedReceipts }
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }

    static func object(for receipt: Receipt, labels: ItemLabels) -> [String: Any] {
        var out: [String: Any] = [
            "id": receipt.id.uuidString.lowercased(),
            "purchasedOn": receipt.purchasedOn.description,
            "pages": receipt.pageAttachmentIDs.count,
            "attachments": "omitted",
            "createdAt": ExchangeNames.instantText(receipt.createdAt),
            "updatedAt": ExchangeNames.instantText(receipt.updatedAt)
        ]
        out["merchant"] = receipt.merchant
        out["title"] = receipt.title
        out["total"] = receipt.total.map(DecimalText.format)
        out["currency"] = receipt.currency
        out["notes"] = receipt.notes
        out["category"] = receipt.categoryID.flatMap { labels.categoryNames[$0] }
        out["tags"] = receipt.tagIDs.compactMap { labels.tagNames[$0] }
        // The `id` of the card in `items` this purchase belongs to.
        out["linkedItemID"] = receipt.linkedItemID.map { $0.uuidString.lowercased() }
        out["returnUntil"] = receipt.returnUntil?.description
        out["warrantyUntil"] = receipt.warrantyUntil?.description
        out["qrText"] = receipt.qrText
        out["archivedAt"] = receipt.archivedAt.map(ExchangeNames.instantText)
        return out
    }

    static func object(for item: WalletItem, labels: ItemLabels, includePIN: Bool) -> [String: Any] {
        var out: [String: Any] = [
            "id": item.id.uuidString.lowercased(),
            "kind": ExchangeNames.kindName(item.kind),
            "organization": item.organization,
            "favorite": item.isFavorite,
            "createdAt": ExchangeNames.instantText(item.createdAt),
            "updatedAt": ExchangeNames.instantText(item.updatedAt)
        ]
        out["displayName"] = item.displayName
        out["cardNumber"] = item.cardNumber
        out["notes"] = item.notes
        out["expiresOn"] = item.expiresOn?.description
        switch item.reminder {
        case .standard: break
        case .off: out["reminderOff"] = true
        case .daysBefore(let days): out["reminderDaysBefore"] = days
        }
        out["color"] = item.colorRGBA.map(ExchangeNames.colorText)
        out["lastUsedAt"] = item.lastUsedAt.map(ExchangeNames.instantText)
        out["archivedAt"] = item.archivedAt.map(ExchangeNames.instantText)
        out["category"] = item.categoryID.flatMap { labels.categoryNames[$0] }
        out["tags"] = item.tagIDs.compactMap { labels.tagNames[$0] }
        if !item.attachmentIDs.isEmpty { out["attachments"] = "omitted" }
        out["barcodes"] = item.barcodes.map { barcode -> [String: Any] in
            var entry: [String: Any] = [
                "symbology": barcode.symbology.rawValue,
                "displayHint": ExchangeNames.hintName(barcode.displayHint),
                "primary": barcode.isPrimary
            ]
            entry["payload"] = barcode.payloadString
            entry["payloadBase64"] = barcode.payloadBytes?.base64EncodedString()
            entry["label"] = barcode.label
            return entry
        }

        var details: [String: Any] = [:]
        switch item.details {
        case .loyaltyCard(let value):
            details["pointsBalance"] = value.pointsBalance.map(DecimalText.format)
        case .membership(let value):
            details["memberName"] = value.memberName
            details["membershipID"] = value.membershipID
            details["level"] = value.level
            details["issuingOrganization"] = value.issuingOrganization
            details["validFrom"] = value.validFrom?.description
        case .giftCard(let value):
            details["balance"] = value.balance.map(DecimalText.format)
            details["currency"] = value.currency
            details["purchasedOn"] = value.purchasedOn?.description
            details["initialValue"] = value.initialValue.map(DecimalText.format)
        case .coupon(let value):
            details["title"] = value.title
            details["description"] = value.descriptionText
            details["discountText"] = value.discountText
            details["promoCode"] = value.promoCode
            details["singleUse"] = value.singleUse
            details["usedAt"] = value.usedAt.map(ExchangeNames.instantText)
            details["validFrom"] = value.validFrom?.description
        case .boardingPass(let value):
            details["passTypeIdentifier"] = value.passTypeIdentifier
            details["serialNumber"] = value.serialNumber
            if value.voided { details["voided"] = true }
            let info = value.info
            details["airline"] = info.airline
            details["passengerName"] = info.passengerName
            details["flightNumber"] = info.flightNumber
            details["originCode"] = info.originCode
            details["destinationCode"] = info.destinationCode
            details["departureAt"] = info.departureAt.map(ExchangeNames.instantText)
            details["departureTimeZone"] = info.departureTimeZone
            details["boardingAt"] = info.boardingAt.map(ExchangeNames.instantText)
            details["seat"] = info.seat
            details["gate"] = info.gate
            details["terminal"] = info.terminal
            details["boardingGroup"] = info.boardingGroup
            details["passExpirationDate"] = info.expirationDate.map(ExchangeNames.instantText)
            details["importedAt"] = info.importedAt.map(ExchangeNames.instantText)
            if !info.rawFields.isEmpty {
                details["rawFields"] = info.rawFields.map { field -> [String: Any] in
                    var out: [String: Any] = ["key": field.key, "value": field.value]
                    out["label"] = field.label
                    return out
                }
            }
        }
        if includePIN, let pin = item.pin { details["pin"] = pin }
        out["details"] = details
        return out
    }

    // MARK: Import

    /// Reads a "kartka-export" file. Every item gets the source `importFile`
    /// and a NEW ID; the ID in the file is kept as `originalID`. An entry that
    /// repeats the ID of an earlier entry in the same file is rejected.
    /// Items are returned for review; nothing is saved, merged or overwritten here.
    /// - Parameters:
    ///   - now: used for missing timestamps.
    ///   - today: used for date validation.
    ///   - makeID: new IDs for entries without a valid `id` and for barcodes.
    public static func parse(_ data: Data, now: Date, today: LocalDate, makeID: () -> UUID = { UUID() }) throws -> JSONImportResult {
        guard data.count <= maximumBytes else { throw JSONExchangeError.tooLarge(limit: maximumBytes) }
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw JSONExchangeError.notJSON
        }
        guard root["format"] as? String == formatName else { throw JSONExchangeError.wrongFormat }
        guard let version = root["version"] as? Int else { throw JSONExchangeError.wrongFormat }
        guard version == formatVersion else { throw JSONExchangeError.unsupportedVersion(version) }
        guard let entries = root["items"] as? [Any] else { throw JSONExchangeError.wrongFormat }
        guard entries.count <= maximumItems else { throw JSONExchangeError.tooManyItems(limit: maximumItems) }

        var result = JSONImportResult(items: [], rejected: [])
        result.receiptsNotImported = (root["receipts"] as? [Any])?.count ?? 0
        var seenIDs = Set<UUID>()
        for (index, entry) in entries.enumerated() {
            guard let object = entry as? [String: Any] else {
                result.rejected.append(.init(index: index, problem: ImportProblem(.notAnObject, message: "not an object")))
                continue
            }
            do {
                let imported = try item(from: object, now: now, today: today, makeID: makeID)
                if let original = imported.originalID, !seenIDs.insert(original).inserted {
                    result.rejected.append(.init(index: index, problem: ImportProblem(.repeatedID, field: "id", message: "id repeats an earlier entry")))
                    continue
                }
                result.items.append(imported)
            } catch let problem as FieldProblem {
                result.rejected.append(.init(index: index, problem: problem.problem))
            } catch {
                result.rejected.append(.init(index: index, problem: ImportProblem(.unreadable, message: "\(error)")))
            }
        }
        return result
    }

    struct FieldProblem: Error {
        let problem: ImportProblem

        init(_ code: ImportProblem.Code, field: String, _ message: String) {
            problem = ImportProblem(code, field: field, message: message)
        }
    }

    /// A string field: absent or null gives nil; any other type is a problem.
    static func string(_ object: [String: Any], _ key: String) throws -> String? {
        guard let value = object[key], !(value is NSNull) else { return nil }
        guard let text = value as? String else { throw FieldProblem(.notText, field: key, "\(key) must be a string") }
        return text
    }

    static func flag(_ object: [String: Any], _ key: String) throws -> Bool {
        guard let value = object[key], !(value is NSNull) else { return false }
        guard let flag = value as? Bool else { throw FieldProblem(.notBoolean, field: key, "\(key) must be true or false") }
        return flag
    }

    static func date(_ object: [String: Any], _ key: String) throws -> LocalDate? {
        guard let text = try string(object, key) else { return nil }
        guard let date = LocalDate(iso: text) else { throw FieldProblem(.notDate, field: key, "\(key) is not a date (YYYY-MM-DD)") }
        return date
    }

    static func instant(_ object: [String: Any], _ key: String) throws -> Date? {
        guard let text = try string(object, key) else { return nil }
        guard let date = ExchangeNames.instant(from: text) else { throw FieldProblem(.notInstant, field: key, "\(key) is not an ISO 8601 time") }
        // Whole milliseconds, as the record stores them (DATA_MODEL §7).
        return date.roundedToMilliseconds
    }

    static func decimal(_ object: [String: Any], _ key: String) throws -> Decimal? {
        guard let value = object[key], !(value is NSNull) else { return nil }
        // Money must be a string; a JSON number may already have lost precision.
        guard let text = value as? String, let number = DecimalText.parse(text) else {
            throw FieldProblem(.notDecimal, field: key, "\(key) must be a decimal string such as \"12.50\"")
        }
        return number
    }

    static func item(from object: [String: Any], now: Date, today: LocalDate, makeID: () -> UUID) throws -> ImportedItem {
        guard let kindName = try string(object, "kind"), let kind = ExchangeNames.kind(named: kindName) else {
            throw FieldProblem(.kindUnknown, field: "kind", "kind is missing or unknown")
        }
        guard let organization = try string(object, "organization") else {
            throw FieldProblem(.organizationMissing, field: "organization", "organization is missing")
        }
        var detailsObject: [String: Any] = [:]
        if let raw = object["details"], !(raw is NSNull) {
            guard let map = raw as? [String: Any] else {
                throw FieldProblem(.detailsMalformed, field: "details", "details must be an object")
            }
            detailsObject = map
        }

        let details: KindDetails
        switch kind {
        case .loyalty:
            details = .loyaltyCard(LoyaltyDetails(pointsBalance: try decimal(detailsObject, "pointsBalance")))
        case .membership:
            details = .membership(MembershipDetails(
                memberName: try string(detailsObject, "memberName"), membershipID: try string(detailsObject, "membershipID"),
                level: try string(detailsObject, "level"), issuingOrganization: try string(detailsObject, "issuingOrganization"),
                validFrom: try date(detailsObject, "validFrom")))
        case .giftCard:
            details = .giftCard(GiftCardDetails(
                balance: try decimal(detailsObject, "balance"), currency: try string(detailsObject, "currency"),
                purchasedOn: try date(detailsObject, "purchasedOn"), initialValue: try decimal(detailsObject, "initialValue")))
        case .coupon:
            details = .coupon(CouponDetails(
                title: try string(detailsObject, "title") ?? "", descriptionText: try string(detailsObject, "description"),
                discountText: try string(detailsObject, "discountText"), promoCode: try string(detailsObject, "promoCode"),
                singleUse: try flag(detailsObject, "singleUse"), usedAt: try instant(detailsObject, "usedAt"),
                validFrom: try date(detailsObject, "validFrom")))
        case .boardingPass:
            // The signature status and the stored pass file are not in the
            // file: only the device can check a signature, so it stays unknown.
            var info = BoardingPassInfo()
            info.airline = try string(detailsObject, "airline")
            info.passengerName = try string(detailsObject, "passengerName")
            info.flightNumber = try string(detailsObject, "flightNumber")
            info.originCode = try string(detailsObject, "originCode")
            info.destinationCode = try string(detailsObject, "destinationCode")
            info.departureAt = try instant(detailsObject, "departureAt")
            info.departureTimeZone = try string(detailsObject, "departureTimeZone")
            info.boardingAt = try instant(detailsObject, "boardingAt")
            info.seat = try string(detailsObject, "seat")
            info.gate = try string(detailsObject, "gate")
            info.terminal = try string(detailsObject, "terminal")
            info.boardingGroup = try string(detailsObject, "boardingGroup")
            info.expirationDate = try instant(detailsObject, "passExpirationDate")
            info.importedAt = try instant(detailsObject, "importedAt")
            if let raw = detailsObject["rawFields"], !(raw is NSNull) {
                guard let list = raw as? [[String: Any]] else {
                    throw FieldProblem(.detailsMalformed, field: "rawFields", "rawFields must be a list of objects")
                }
                info.rawFields = try list.map { entry -> PassFieldValue in
                    guard let key = try string(entry, "key"), let value = try string(entry, "value") else {
                        throw FieldProblem(.detailsMalformed, field: "rawFields", "a raw field needs key and value")
                    }
                    return PassFieldValue(key: key, label: try string(entry, "label"), value: value)
                }
            }
            details = .boardingPass(BoardingPassIdentity(
                passTypeIdentifier: try string(detailsObject, "passTypeIdentifier") ?? "",
                serialNumber: try string(detailsObject, "serialNumber") ?? "",
                voided: try flag(detailsObject, "voided"), info: info))
        }

        var barcodes: [Barcode] = []
        if let list = object["barcodes"], !(list is NSNull) {
            guard let entries = list as? [[String: Any]] else { throw FieldProblem(.barcodesMalformed, field: "barcodes", "barcodes must be a list of objects") }
            for entry in entries {
                guard let name = try string(entry, "symbology"), let symbology = Symbology(rawValue: name) else {
                    throw FieldProblem(.symbologyUnknown, field: "symbology", "barcode symbology is missing or unknown")
                }
                var bytes: Data?
                if let encoded = try string(entry, "payloadBase64") {
                    guard let decoded = Data(base64Encoded: encoded) else { throw FieldProblem(.notBase64, field: "payloadBase64", "payloadBase64 is not base64") }
                    bytes = decoded
                }
                let hintName = try string(entry, "displayHint") ?? "none"
                guard let hint = ExchangeNames.hint(named: hintName) else { throw FieldProblem(.displayHintUnknown, field: "displayHint", "displayHint is unknown") }
                barcodes.append(Barcode(id: makeID(), symbology: symbology, payloadString: try string(entry, "payload"),
                                        payloadBytes: bytes, displayHint: hint, isPrimary: try flag(entry, "primary"),
                                        label: try string(entry, "label")))
            }
        }

        var color: UInt32?
        if let text = try string(object, "color") {
            guard let parsed = ExchangeNames.color(from: text) else { throw FieldProblem(.colorInvalid, field: "color", "color must look like #RRGGBBAA") }
            color = parsed
        }
        var tagNames: [String] = []
        if let list = object["tags"], !(list is NSNull) {
            guard let names = list as? [String] else { throw FieldProblem(.tagsMalformed, field: "tags", "tags must be a list of strings") }
            tagNames = names
        }

        var reminder = ItemReminder.standard
        if try flag(object, "reminderOff") {
            reminder = .off
        } else if let raw = object["reminderDaysBefore"], !(raw is NSNull) {
            // A whole number only; true/false and fractions are not a number of days.
            // JSON true/false also arrive as numbers; their stored type ("c" or "B")
            // tells them apart on both Apple platforms and Linux.
            guard let number = raw as? NSNumber, !(["c", "B"].contains(String(cString: number.objCType))),
                  let days = Int(exactly: number.doubleValue) else {
                throw FieldProblem(.notNumber, field: "reminderDaysBefore", "reminderDaysBefore must be a whole number")
            }
            reminder = .daysBefore(days)
        }

        let originalID = (try string(object, "id")).flatMap { UUID(uuidString: $0) }
        let id = makeID()
        let createdAt = try instant(object, "createdAt") ?? now
        let item = WalletItem(
            id: id, organization: organization, displayName: try string(object, "displayName"),
            cardNumber: try string(object, "cardNumber"), barcodes: barcodes, notes: try string(object, "notes"),
            expiresOn: try date(object, "expiresOn"), details: details, source: .importFile,
            pin: try string(detailsObject, "pin"), isFavorite: try flag(object, "favorite"), colorRGBA: color, reminder: reminder,
            createdAt: createdAt, updatedAt: try instant(object, "updatedAt") ?? createdAt,
            lastUsedAt: try instant(object, "lastUsedAt"), archivedAt: try instant(object, "archivedAt"))
        return ImportedItem(item: item, categoryName: try string(object, "category"), tagNames: tagNames,
                            issues: ItemValidator.issues(in: item, today: today), originalID: originalID)
    }
}
