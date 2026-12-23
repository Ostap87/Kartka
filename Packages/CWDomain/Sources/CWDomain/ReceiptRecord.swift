// Kartka — CWDomain. Receipt ↔ stored record (DATA_MODEL §5.1).
//
// A receipt is stored as two canonical CBOR maps keyed by field number:
//   header (#1–#13)  what the receipt list, search by shop and the reminders
//                    need, decrypted at unlock
//   body   (#30–#33) notes, the linked card, the QR text and the page images
// A receipt has no secrets part. Encryption is a separate layer.
//
// The same rules as for items apply: absent values are left out, top-level
// fields this version does not know are kept and written back unchanged, and
// a field number is never reused. The numbers are not frozen until the first
// release that stores receipts (DATA_MODEL §7).

import Foundation

/// A receipt plus any top-level fields a newer app version wrote.
public struct ReceiptRecord: Equatable, Sendable {
    public var receipt: Receipt
    public var unknownHeader: [CBORPair]
    public var unknownBody: [CBORPair]

    public init(receipt: Receipt, unknownHeader: [CBORPair] = [], unknownBody: [CBORPair] = []) {
        self.receipt = receipt
        self.unknownHeader = unknownHeader
        self.unknownBody = unknownBody
    }
}

/// The two plaintext parts, each a canonical CBOR map.
public struct EncodedReceiptRecord: Equatable, Sendable {
    public var header: Data
    public var body: Data

    public init(header: Data, body: Data) {
        self.header = header
        self.body = body
    }
}

/// What the receipt list shows, read from the header part alone.
public struct ReceiptHeader: Equatable, Sendable {
    public var id: UUID
    public var purchasedOn: LocalDate
    public var merchant: String?
    public var title: String?
    public var total: Decimal?
    public var currency: String?
    public var categoryID: UUID?
    public var tagIDs: [UUID]
    public var returnUntil: LocalDate?
    public var warrantyUntil: LocalDate?
    public var createdAt: Date
    public var updatedAt: Date
    public var archivedAt: Date?
    public var deletedAt: Date?

    public init(receipt: Receipt) {
        id = receipt.id
        purchasedOn = receipt.purchasedOn
        merchant = receipt.merchant
        title = receipt.title
        total = receipt.total
        currency = receipt.currency
        categoryID = receipt.categoryID
        tagIDs = receipt.tagIDs
        returnUntil = receipt.returnUntil
        warrantyUntil = receipt.warrantyUntil
        createdAt = receipt.createdAt
        updatedAt = receipt.updatedAt
        archivedAt = receipt.archivedAt
        deletedAt = receipt.deletedAt
    }

    init(id: UUID, purchasedOn: LocalDate, createdAt: Date, updatedAt: Date) {
        self.id = id
        self.purchasedOn = purchasedOn
        self.tagIDs = []
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public enum ReceiptRecordCodec {
    public static let schemaVersion = 1

    private typealias Writer = ItemRecordCodec.Writer
    private typealias Reader = ItemRecordCodec.Reader

    public static func encode(_ record: ReceiptRecord) throws -> EncodedReceiptRecord {
        let receipt = record.receipt

        var header = Writer(part: .header)
        header.put(1, .text(receipt.purchasedOn.description))
        header.put(2, receipt.merchant.map(CBORValue.text))
        header.put(3, receipt.title.map(CBORValue.text))
        header.put(4, try receipt.total.map { try ItemRecordCodec.decimalValue($0, .header, 4) })
        header.put(5, receipt.currency.map(CBORValue.text))
        header.put(6, receipt.categoryID.map(ItemRecordCodec.uuidValue))
        header.put(7, .array(receipt.tagIDs.map(ItemRecordCodec.uuidValue)))
        header.put(8, receipt.returnUntil.map { .text($0.description) })
        header.put(9, receipt.warrantyUntil.map { .text($0.description) })
        header.put(10, try ItemRecordCodec.instant(receipt.createdAt, .header, 10))
        header.put(11, try ItemRecordCodec.instant(receipt.updatedAt, .header, 11))
        header.put(12, try receipt.archivedAt.map { try ItemRecordCodec.instant($0, .header, 12) })
        header.put(13, try receipt.deletedAt.map { try ItemRecordCodec.instant($0, .header, 13) })

        var body = Writer(part: .body)
        body.put(30, receipt.notes.map(CBORValue.text))
        body.put(31, receipt.linkedItemID.map(ItemRecordCodec.uuidValue))
        body.put(32, receipt.qrText.map(CBORValue.text))
        body.put(33, .array(receipt.pageAttachmentIDs.map(ItemRecordCodec.uuidValue)))

        return EncodedReceiptRecord(header: try header.finish(adding: record.unknownHeader),
                                    body: try body.finish(adding: record.unknownBody))
    }

    public static func decode(id: UUID, _ encoded: EncodedReceiptRecord) throws -> ReceiptRecord {
        var header = try Reader(try CBOR.decode(encoded.header), part: .header)
        var body = try Reader(try CBOR.decode(encoded.body), part: .body)
        let listing = try readHeader(id: id, &header)

        let notes = try body.text(30)
        let linkedItemID = try body.uuid(31)
        let qrText = try body.text(32)
        guard let list = body.take(33) else { throw RecordError.missing(.body, field: 33) }
        guard case .array(let values) = list else { throw RecordError.wrongType(.body, field: 33) }
        let pages = try values.map { try ItemRecordCodec.uuid(from: $0, .body, 33) }

        let receipt = Receipt(
            id: id, purchasedOn: listing.purchasedOn, merchant: listing.merchant, title: listing.title,
            total: listing.total, currency: listing.currency, notes: notes, categoryID: listing.categoryID,
            tagIDs: listing.tagIDs, linkedItemID: linkedItemID, returnUntil: listing.returnUntil,
            warrantyUntil: listing.warrantyUntil, qrText: qrText, pageAttachmentIDs: pages,
            createdAt: listing.createdAt, updatedAt: listing.updatedAt, archivedAt: listing.archivedAt,
            deletedAt: listing.deletedAt)
        return ReceiptRecord(receipt: receipt, unknownHeader: header.rest, unknownBody: body.rest)
    }

    /// Reads the header part alone, so the list of receipts is shown without
    /// opening notes, QR text or images.
    public static func decodeHeader(id: UUID, _ header: Data) throws -> ReceiptHeader {
        var reader = try Reader(try CBOR.decode(header), part: .header)
        return try readHeader(id: id, &reader)
    }

    private static func readHeader(id: UUID, _ header: inout Reader) throws -> ReceiptHeader {
        guard let purchasedOn = try header.localDate(1) else { throw RecordError.missing(.header, field: 1) }
        var out = ReceiptHeader(id: id, purchasedOn: purchasedOn, createdAt: try header.requiredInstant(10),
                                updatedAt: try header.requiredInstant(11))
        out.merchant = try header.text(2)
        out.title = try header.text(3)
        out.total = try header.decimal(4)
        out.currency = try header.text(5)
        out.categoryID = try header.uuid(6)
        if let list = header.take(7) {
            guard case .array(let values) = list else { throw RecordError.wrongType(.header, field: 7) }
            out.tagIDs = try values.map { try ItemRecordCodec.uuid(from: $0, .header, 7) }
        }
        out.returnUntil = try header.localDate(8)
        out.warrantyUntil = try header.localDate(9)
        out.archivedAt = try header.instant(12)
        out.deletedAt = try header.instant(13)
        return out
    }
}
