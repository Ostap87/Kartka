import XCTest
@testable import CWDomain

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let today = LocalDate(year: 2026, month: 12, day: 5)!

private func day(_ iso: String) -> LocalDate { LocalDate(iso: iso)! }
private func money(_ text: String) -> Decimal { Decimal(string: text)! }

private func receipt(on date: String = "2026-12-01", merchant: String? = "Епіцентр", title: String? = nil,
                     notes: String? = nil, pages: Int = 1, created: TimeInterval = 0,
                     archived: Bool = false, deleted: Bool = false) -> Receipt {
    Receipt(purchasedOn: day(date), merchant: merchant, title: title, notes: notes,
            pageAttachmentIDs: (0..<pages).map { _ in UUID() },
            createdAt: t0.addingTimeInterval(created), updatedAt: t0.addingTimeInterval(created),
            archivedAt: archived ? t0 : nil, deletedAt: deleted ? t0 : nil)
}

// Synthetic receipts: no real shop data.
private let ukrainianReceipt = """
ТОВ "ПРИКЛАД-МАРКЕТ"
м. Київ, вул. Прикладна, 1
ПН 123456789012
Молоко 2,5%   2 x 42,50      85,00
Хліб                         31,90
ЗНИЖКА                        5,00
СУМА                        111,90 ГРН
ПДВ А 20%                    18,65
КАРТКА                      111,90
ЧЕК № 0001234   05.12.2026 14:32:07
ФН 3000123456
"""

private let englishReceipt = """
STORE 42
Date: 12/05/2026
SUBTOTAL 1,000.00
TAX 10.80
TOTAL $1,010.80
CASH 1,020.00
CHANGE 9.20
"""

final class ReceiptValidatorTests: XCTestCase {
    func testAValidReceiptHasNoIssues() {
        var item = receipt()
        item.total = money("1499.90")
        item.currency = "UAH"
        item.returnUntil = day("2026-12-15")
        item.warrantyUntil = day("2028-12-01")
        XCTAssertEqual(ReceiptValidator.issues(in: item, today: today), [])
    }

    func testAReceiptNeedsItsImage() {
        XCTAssertEqual(ReceiptValidator.issues(in: receipt(pages: 0), today: today), [.noPages])
        XCTAssertEqual(ReceiptValidator.issues(in: receipt(pages: 11), today: today), [.tooManyPages(limit: 10)])
        var repeated = receipt()
        repeated.pageAttachmentIDs.append(repeated.pageAttachmentIDs[0])
        XCTAssertEqual(ReceiptValidator.issues(in: repeated, today: today), [.duplicatePages])
    }

    func testDates() {
        XCTAssertEqual(ReceiptValidator.issues(in: receipt(on: "2026-12-06"), today: today), [.purchaseInFuture])
        XCTAssertEqual(ReceiptValidator.issues(in: receipt(on: "2026-12-05"), today: today), [])
        var item = receipt()
        item.returnUntil = day("2026-11-30")
        item.warrantyUntil = day("2026-11-30")
        XCTAssertEqual(ReceiptValidator.issues(in: item, today: today), [.returnBeforePurchase, .warrantyBeforePurchase])
        item.returnUntil = item.purchasedOn
        item.warrantyUntil = item.purchasedOn
        XCTAssertEqual(ReceiptValidator.issues(in: item, today: today), [])
    }

    func testTotalAndCurrency() {
        var item = receipt()
        item.total = money("10")
        XCTAssertEqual(ReceiptValidator.issues(in: item, today: today), [.currencyMissing])
        item.currency = "грн"
        XCTAssertEqual(ReceiptValidator.issues(in: item, today: today), [.currencyInvalid])
        item.currency = "UAH"
        item.total = money("10.999")
        XCTAssertEqual(ReceiptValidator.issues(in: item, today: today), [.totalTooPrecise(maximumFractionDigits: 2)])
        item.total = money("-1")
        XCTAssertEqual(ReceiptValidator.issues(in: item, today: today), [.totalNegative])
        item.total = money("1000000000.01")
        XCTAssertEqual(ReceiptValidator.issues(in: item, today: today), [.totalTooLarge])
        item.total = money("10.5")
        item.currency = "JPY"
        XCTAssertEqual(ReceiptValidator.issues(in: item, today: today), [.totalTooPrecise(maximumFractionDigits: 0)])
        // A currency without a total is allowed: the user may fill the total in later.
        item.total = nil
        XCTAssertEqual(ReceiptValidator.issues(in: item, today: today), [])
    }

    func testTextLimitsTagsAndTimestamps() {
        var item = receipt(merchant: String(repeating: "м", count: 81), title: String(repeating: "т", count: 81))
        XCTAssertEqual(ReceiptValidator.issues(in: item, today: today),
                       [.textTooLong(field: "merchant", limit: 80), .textTooLong(field: "title", limit: 80)])
        item = receipt()
        let tag = UUID()
        item.tagIDs = [tag, tag]
        item.updatedAt = t0.addingTimeInterval(-1)
        XCTAssertEqual(ReceiptValidator.issues(in: item, today: today), [.duplicateTags, .updatedBeforeCreated])
    }

    func testReturnAndWarrantyWindows() {
        var item = receipt()
        XCTAssertNil(item.isReturnOpen(today: today))
        XCTAssertNil(item.isUnderWarranty(today: today))
        item.returnUntil = today
        item.warrantyUntil = day("2026-12-04")
        XCTAssertEqual(item.isReturnOpen(today: today), true)   // the last day still counts
        XCTAssertEqual(item.isUnderWarranty(today: today), false)
    }
}

final class ReceiptListingTests: XCTestCase {
    func testFilterSortAndDateRange() {
        let older = receipt(on: "2026-10-01")
        let sameDayFirst = receipt(on: "2026-11-20", created: 10)
        let sameDayLater = receipt(on: "2026-11-20", created: 20)
        let newest = receipt(on: "2026-12-01")
        let archived = receipt(archived: true)
        let deleted = receipt(deleted: true)
        let all = [older, sameDayFirst, archived, newest, deleted, sameDayLater]

        let active = ReceiptListing.filter(all, .active)
        XCTAssertEqual(active.map(\.id), [older, sameDayFirst, newest, sameDayLater].map(\.id))
        XCTAssertEqual(ReceiptListing.filter(all, .archived).map(\.id), [archived.id])
        XCTAssertEqual(ReceiptListing.filter(all, .deleted).map(\.id), [deleted.id])

        let expected = [newest, sameDayLater, sameDayFirst, older].map(\.id)
        XCTAssertEqual(ReceiptListing.sorted(active).map(\.id), expected)
        XCTAssertEqual(ReceiptListing.sorted(active.reversed()).map(\.id), expected)

        XCTAssertEqual(ReceiptListing.purchased(active, from: day("2026-11-20"), through: day("2026-11-30")).map(\.id),
                       [sameDayFirst, sameDayLater].map(\.id))
        XCTAssertEqual(ReceiptListing.purchased(active, from: day("2026-12-01")).map(\.id), [newest.id])
        XCTAssertEqual(ReceiptListing.purchased(active, through: day("2026-10-01")).map(\.id), [older.id])
        XCTAssertEqual(ReceiptListing.purchased(active).count, 4)
    }

    func testSearch() {
        let drill = receipt(merchant: "ЕПІЦЕНТР", title: "Дриль", notes: "гарантія 2 роки")
        let shoes = receipt(merchant: "Sport Shop", title: "Кросівки")
        let all = [drill, shoes]
        XCTAssertEqual(ReceiptListing.search(all, query: "епіцентр").map(\.id), [drill.id])
        XCTAssertEqual(ReceiptListing.search(all, query: "дриль гарантія").map(\.id), [drill.id])
        XCTAssertEqual(ReceiptListing.search(all, query: "shop кросівки").map(\.id), [shoes.id])
        XCTAssertEqual(ReceiptListing.search(all, query: "дриль shop").map(\.id), [])
        XCTAssertEqual(ReceiptListing.search(all, query: "  ").map(\.id), all.map(\.id))
    }
}

final class ReceiptTextScannerTests: XCTestCase {
    func testUkrainianReceipt() {
        let suggestion = ReceiptTextScanner.suggestion(from: ukrainianReceipt, today: today)
        XCTAssertEqual(suggestion, ReceiptSuggestion(purchasedOn: day("2026-12-05"), dateIsAmbiguous: false,
                                                     total: money("111.90"), currency: "UAH"))
        // The tax, discount and payment lines are not totals.
        XCTAssertEqual(ReceiptTextScanner.totals(in: ukrainianReceipt).map(\.amount), [money("111.90")])
        XCTAssertEqual(ReceiptTextScanner.dates(in: ukrainianReceipt).map(\.date), [day("2026-12-05")])
    }

    func testEnglishReceiptWithAnAmbiguousDate() {
        let suggestion = ReceiptTextScanner.suggestion(from: englishReceipt, today: today)
        // 12/05 could be 12 May or 5 December; the day-first reading is returned and marked.
        XCTAssertEqual(suggestion, ReceiptSuggestion(purchasedOn: day("2026-05-12"), dateIsAmbiguous: true,
                                                     total: money("1010.80"), currency: "USD"))
    }

    func testDateForms() {
        func dates(_ text: String) -> [String] { ReceiptTextScanner.dates(in: text).map(\.date.description) }
        XCTAssertEqual(dates("05.12.2026"), ["2026-12-05"])
        XCTAssertEqual(dates("5.1.2026"), ["2026-01-05"])
        XCTAssertEqual(dates("Дата: 05-12-2026."), ["2026-12-05"])
        XCTAssertEqual(dates("2026-12-05T10:15:00"), ["2026-12-05"])
        XCTAssertEqual(dates("2026.12.05 / 2026/12/04"), ["2026-12-05", "2026-12-04"])
        XCTAssertEqual(dates("05.12.26"), ["2026-12-05"])
        XCTAssertEqual(dates("05/12/26"), ["2026-12-05"])
        XCTAssertEqual(dates("29.02.2028 29.02.2027"), ["2028-02-29"])   // 2027 is not a leap year
        XCTAssertEqual(dates("05.12.2026\n05.12.2026"), ["2026-12-05"])  // repeats are listed once
        XCTAssertFalse(ReceiptTextScanner.dates(in: "25/12/2026")[0].isAmbiguous)   // 25 can only be a day
        XCTAssertFalse(ReceiptTextScanner.dates(in: "05/05/2026")[0].isAmbiguous)
        XCTAssertTrue(ReceiptTextScanner.dates(in: "05/06/2026")[0].isAmbiguous)
    }

    func testThingsThatAreNotDates() {
        for text in ["31.02.2026", "32.01.2026", "05.13.2026", "044-123-45-67", "10.0.0.1", "1.234.56", "14:32:07",
                     "05-12-26", "05.12.1989", "05.12.2100", "2,5%", "123456789012", "05.12.", "0001234"] {
            XCTAssertEqual(ReceiptTextScanner.dates(in: text), [], text)
        }
    }

    func testThePurchaseDateIsTheLatestDateThatIsNotInTheFuture() {
        let text = "Ліцензія від 01.03.2020\nЧек 04.12.2026\nПовернення до 18.12.2026"
        XCTAssertEqual(ReceiptTextScanner.suggestion(from: text, today: today).purchasedOn, day("2026-12-04"))
        XCTAssertNil(ReceiptTextScanner.suggestion(from: "Дійсний до 18.12.2026", today: today).purchasedOn)
        XCTAssertNil(ReceiptTextScanner.suggestion(from: "", today: today).purchasedOn)
    }

    func testAmountDueWinsOverTotal() {
        let text = "СУМА 120,00\nЗАОКРУГЛЕННЯ 0,10\nДО СПЛАТИ 119,90\nГОТІВКА 200,00\nРЕШТА 80,10"
        XCTAssertEqual(ReceiptTextScanner.totals(in: text).map(\.rank), [1, 2])
        XCTAssertEqual(ReceiptTextScanner.suggestion(from: text, today: today).total, money("119.90"))
    }

    func testTheLastTotalWinsAmongEqualLines() {
        XCTAssertEqual(ReceiptTextScanner.suggestion(from: "РАЗОМ 50,00\nВСЬОГО 45,00", today: today).total, money("45"))
    }

    func testAmountOnTheNextLine() {
        XCTAssertEqual(ReceiptTextScanner.suggestion(from: "ВСЬОГО\n1 234,56 грн", today: today).total, money("1234.56"))
        // The next line is used only when it holds nothing but an amount.
        XCTAssertNil(ReceiptTextScanner.suggestion(from: "ВСЬОГО\nКАРТКА 99,00", today: today).total)
        XCTAssertNil(ReceiptTextScanner.suggestion(from: "TOTAL", today: today).total)
    }

    func testAmountsOnALine() {
        func amount(_ line: String) -> Decimal? { ReceiptTextScanner.amount(inLine: line) }
        XCTAssertEqual(amount("TOTAL 15"), money("15"))
        XCTAssertEqual(amount("СУМА 111,90."), money("111.90"))
        XCTAssertEqual(amount("СУМА ЗІ ЗНИЖКОЮ 20% 80,00"), money("80"))
        XCTAssertEqual(amount("СУМА 1 234 567,89"), money("1234567.89"))
        XCTAssertEqual(amount("СУМА 12 345,00"), money("12345"))
        XCTAssertEqual(amount("TOTAL 3 15,00"), money("15"))   // "3" is not a group of thousands
        XCTAssertEqual(amount("TOTAL 0,00 UAH 25,50"), money("25.5"))
        XCTAssertNil(amount("TOTAL 0,00"))
        XCTAssertNil(amount("TOTAL"))
    }

    func testSingleNumbers() {
        func chunk(_ text: String) -> Decimal? { ReceiptTextScanner.amount(fromChunk: text) }
        XCTAssertEqual(chunk("150"), money("150"))
        XCTAssertEqual(chunk("150,5"), money("150.5"))
        XCTAssertEqual(chunk("150.50"), money("150.5"))
        XCTAssertEqual(chunk("1234,56"), money("1234.56"))
        XCTAssertEqual(chunk("1.234,56"), money("1234.56"))
        XCTAssertEqual(chunk("1,234.56"), money("1234.56"))
        XCTAssertEqual(chunk("12,345,678.90"), money("12345678.9"))
        // Doubtful forms give nothing rather than a guess.
        for text in ["1,234", "1.234", "1.234.56", "1,23,456.00", "1234,567.00", ",50", "50,", "", "1..5", "12a",
                     "1234567890123"] {
            XCTAssertNil(chunk(text), text)
        }
    }

    func testTotalWordsMustBeWholeWords() {
        // "SUBTOTAL" and a word that merely contains "TAX" or "VAT" must not confuse the scan.
        XCTAssertEqual(ReceiptTextScanner.totals(in: "SUBTOTAL 10.00").count, 0)
        XCTAssertEqual(ReceiptTextScanner.totals(in: "PRIVATE TAXI TOTAL 10.00").map(\.amount), [money("10")])
        XCTAssertEqual(ReceiptTextScanner.totals(in: "СУМА ПДВ 18,65").count, 0)
        XCTAssertEqual(ReceiptTextScanner.totals(in: "СУМА ЗНИЖКИ 5,00").count, 0)
        XCTAssertEqual(ReceiptTextScanner.totals(in: "сума до сплати 99,00").map(\.rank), [2])
    }

    func testCurrency() {
        XCTAssertEqual(ReceiptTextScanner.currency(in: "СУМА 10,00 грн."), "UAH")
        XCTAssertEqual(ReceiptTextScanner.currency(in: "10,00 ₴"), "UAH")
        XCTAssertEqual(ReceiptTextScanner.currency(in: "TOTAL €5.00 EUR"), "EUR")
        XCTAssertEqual(ReceiptTextScanner.currency(in: "RAZEM 12,00 zł"), "PLN")
        XCTAssertNil(ReceiptTextScanner.currency(in: "10 USD = 420 ГРН"))   // two currencies: no guess
        XCTAssertNil(ReceiptTextScanner.currency(in: "TOTAL 10.00"))
        XCTAssertNil(ReceiptTextScanner.currency(in: "EUROPE"))            // part of a word is not a currency
    }

    func testNoBreakSpacesAndVeryLongText() {
        XCTAssertEqual(ReceiptTextScanner.suggestion(from: "СУМА\u{00A0}1\u{00A0}234,56", today: today).total,
                       money("1234.56"))
        let long = String(repeating: "x", count: ReceiptTextScanner.maximumCharacters) + "\nСУМА 10,00 05.12.2026"
        XCTAssertEqual(ReceiptTextScanner.suggestion(from: long, today: today),
                       ReceiptSuggestion(purchasedOn: nil, dateIsAmbiguous: false, total: nil, currency: nil))
    }
}
