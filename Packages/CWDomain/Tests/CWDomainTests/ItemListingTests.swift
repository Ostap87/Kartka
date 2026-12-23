import XCTest
@testable import CWDomain

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

private func item(_ organization: String, name: String? = nil, number: String? = nil, barcode: String? = nil,
                  notes: String? = nil, created: TimeInterval = 0, used: TimeInterval? = nil,
                  pinned: UInt16? = nil, rank: String? = nil, archived: Bool = false, deleted: Bool = false) -> WalletItem {
    WalletItem(
        organization: organization, displayName: name, cardNumber: number,
        barcodes: barcode.map { [Barcode(symbology: .code128, payloadString: $0)] } ?? [], notes: notes,
        pinnedRank: pinned, customRank: rank,
        createdAt: t0.addingTimeInterval(created), updatedAt: t0.addingTimeInterval(created),
        lastUsedAt: used.map { t0.addingTimeInterval($0) },
        archivedAt: archived ? t0 : nil, deletedAt: deleted ? t0 : nil)
}

final class ItemListingTests: XCTestCase {
    func testFilterSeparatesActiveArchivedAndDeleted() {
        let active = item("A")
        let archived = item("B", archived: true)
        let deleted = item("C", deleted: true)
        let archivedThenDeleted = item("D", archived: true, deleted: true)
        let all = [active, archived, deleted, archivedThenDeleted]
        XCTAssertEqual(ItemListing.filter(all, .active).map(\.id), [active.id])
        XCTAssertEqual(ItemListing.filter(all, .archived).map(\.id), [archived.id])
        XCTAssertEqual(ItemListing.filter(all, .deleted).map(\.id), [deleted.id, archivedThenDeleted.id])
    }

    func testSortOrdersWithoutPins() {
        let a = item("Аврора", created: 0, used: 100, rank: "b")
        let b = item("atb", created: 10)
        let c = item("Сільпо", created: 20, used: 50, rank: "a")
        let d = item("ATB", name: "друга", created: 30)
        let all = [a, b, c, d]
        // Used items first (latest first), then never-used items, newest first.
        XCTAssertEqual(ItemListing.sorted(all, by: .recentlyUsed).map(\.id), [a, c, d, b].map(\.id))
        // Case is ignored; an item without a display name comes before one with a name.
        XCTAssertEqual(ItemListing.sorted(all, by: .name).map(\.id), [b, d, a, c].map(\.id))
        XCTAssertEqual(ItemListing.sorted(all, by: .created).map(\.id), [d, c, b, a].map(\.id))
        // Ranked items in rank order, then the rest by name.
        XCTAssertEqual(ItemListing.sorted(all, by: .custom).map(\.id), [c, a, b, d].map(\.id))
    }

    func testPinnedItemsAlwaysComeFirstInPinOrder() {
        let a = item("Аврора", created: 0, used: 100)
        let b = item("atb", created: 10)
        let c = item("Сільпо", created: 20, used: 50, pinned: 1)
        let d = item("ATB", name: "друга", created: 30, pinned: 0)
        let all = [a, b, c, d]
        XCTAssertEqual(ItemListing.sorted(all, by: .recentlyUsed).map(\.id), [d, c, a, b].map(\.id))
        XCTAssertEqual(ItemListing.sorted(all, by: .name).map(\.id), [d, c, b, a].map(\.id))
        XCTAssertEqual(ItemListing.sorted(all, by: .created).map(\.id), [d, c, b, a].map(\.id))
    }

    func testSortDoesNotDependOnInputOrder() {
        // Same names and dates: only the ID can decide, and it must always decide the same way.
        let items = (0..<8).map { _ in item("Same", created: 5, used: 5, pinned: 2, rank: "x") }
        for sort in [ItemSort.recentlyUsed, .name, .created, .custom, .expiration] {
            let forward = ItemListing.sorted(items, by: sort).map(\.id)
            let backward = ItemListing.sorted(items.reversed(), by: sort).map(\.id)
            XCTAssertEqual(forward, backward)
            XCTAssertEqual(forward, items.map(\.id).sorted { $0.uuidString < $1.uuidString })
        }
    }

    func testSearchByNameIgnoresCaseAndNeedsEveryWord() {
        let silpo = item("СІЛЬПО", name: "Власний рахунок")
        let atb = item("АТБ")
        let all = [silpo, atb]
        XCTAssertEqual(ItemListing.search(all, query: "сільпо").map(\.id), [silpo.id])
        XCTAssertEqual(ItemListing.search(all, query: "  рахунок   сіль ").map(\.id), [silpo.id])
        XCTAssertEqual(ItemListing.search(all, query: "сільпо атб").map(\.id), [])
        XCTAssertEqual(ItemListing.search(all, query: "   ").map(\.id), all.map(\.id))
    }

    func testSearchByNumberIgnoresSeparators() {
        let card = item("Shop", number: "0012-3456")
        let coded = item("Other", barcode: "abc-123.9")
        let all = [card, coded]
        XCTAssertEqual(ItemListing.search(all, query: "1234 56").map(\.id), [card.id])
        XCTAssertEqual(ItemListing.search(all, query: "12-34").map(\.id), [card.id])
        XCTAssertEqual(ItemListing.search(all, query: "ABC1239").map(\.id), [coded.id])
        XCTAssertEqual(ItemListing.search(all, query: "shop 3456").map(\.id), [card.id])
        XCTAssertEqual(ItemListing.search(all, query: "9999").map(\.id), [])
        // A query made only of separators has no number form and matches nothing.
        XCTAssertEqual(ItemListing.search(all, query: "-").map(\.id), [])
    }

    func testSearchReadsNotesOnlyWhenAsked() {
        let noted = item("Shop", notes: "Картка мами")
        XCTAssertEqual(ItemListing.search([noted], query: "мами").count, 0)
        XCTAssertEqual(ItemListing.search([noted], query: "МАМИ", includeNotes: true).count, 1)
    }

    func testSearchKeepsTheOrderOfItsInput() {
        let items = [item("B shop"), item("A shop"), item("C shop")]
        XCTAssertEqual(ItemListing.search(items, query: "shop").map(\.id), items.map(\.id))
    }
}
