import Foundation
import Testing

@testable import NestZone

/// The scanner's parser on the kinds of paper the house actually gets. Rows are
/// what Vision hands back: one line of the page each.
struct ReceiptParserTests {

    private static let calendar = Calendar(identifier: .gregorian)

    private static let now = date(2026, 12, 25)

    private static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    private func read(_ rows: [String], _ kind: ScanParser.Kind = .receipt) -> ScanDraft {
        ScanParser.parse(rows: rows, kind: kind, now: Self.now)
    }

    @Test func englishSupermarket() {
        let draft = read([
            "CORNER MARKET", "12 High Street", "25/12/2026 17:42",
            "Milk 2 $3.20", "Eggs $4.10", "Tomatoes $5.40", "Bread $3.60", "Shampoo $7.90",
            "TOTAL $24.20", "VISA $24.20",
        ])
        #expect(draft.merchant == "CORNER MARKET")
        #expect(draft.date == Self.date(2026, 12, 25))
        #expect(draft.total == 2420)
        #expect(draft.currency == "USD")
        #expect(draft.lines.map(\.amount) == [320, 410, 540, 360, 790])
    }

    @Test func turkishMarketWithStars() {
        let draft = read([
            "MİGROS TİCARET A.Ş.", "TARİH: 20.12.2026 SAAT: 14:05", "FİŞ NO: 0042",
            "SÜT 1L %1 *42,50", "YUMURTA 10LU %1 *89,90", "DOMATES %1 *37,60",
            "TOPKDV *1,68", "TOPLAM *170,00", "NAKİT *200,00", "PARA ÜSTÜ *30,00",
        ])
        #expect(draft.merchant == "MİGROS TİCARET A.Ş.")
        #expect(draft.date == Self.date(2026, 12, 20))
        #expect(draft.total == 17000)
        #expect(draft.currency == nil)
        #expect(draft.lines.map(\.name) == ["SÜT 1L", "YUMURTA 10LU", "DOMATES"])
        #expect(draft.lines.map(\.amount) == [4250, 8990, 3760])
    }

    @Test func turkishDiscountAndGrandTotal() {
        let draft = read([
            "BİM", "18/12/2026",
            "PEYNİR *120,00", "İNDİRİM *-20,00",
            "ARA TOPLAM *100,00", "KDV *1,00", "GENEL TOPLAM 100,00 TL",
        ])
        #expect(draft.total == 10000)
        #expect(draft.currency == "TRY")
        #expect(draft.lines.map(\.amount) == [12000, -2000])
    }

    @Test func swedishGroceriesWithMoms() {
        let draft = read([
            "ICA NÄRA", "2026-12-23 18:01",
            "Mjölk 1,5% 16,95", "Bröd 32,50", "Kaffe 59,90",
            "Summa 109,35", "Moms 12% 11,72", "Kort 109,35",
        ])
        #expect(draft.merchant == "ICA NÄRA")
        #expect(draft.date == Self.date(2026, 12, 23))
        #expect(draft.total == 10935)
        #expect(draft.lines.count == 3)
    }

    @Test func swedishAttBetalaWins() {
        let draft = read([
            "COOP", "Ost 89,00", "Totalt 89,00", "Öresavrundning 0,00", "ATT BETALA 89,00 SEK",
        ])
        #expect(draft.total == 8900)
        #expect(draft.currency == "SEK")
    }

    @Test func totalSplitOverTwoRows() {
        let draft = read(["Café Lumen", "Flat white 4.50", "TOTAL", "€4.50"])
        #expect(draft.total == 450)
        #expect(draft.currency == "EUR")
    }

    @Test func neverAddsUpATotal() {
        let draft = read(["Kiosk", "Water 1.00", "Gum 0.50"])
        #expect(draft.total == nil)
        #expect(draft.date == nil)
        #expect(draft.lines.count == 2)
    }

    @Test func subtotalAndTaxAreNotTheTotal() {
        let draft = read([
            "THE DINER", "Burger 12.00", "Subtotal 12.00", "Sales tax 0.96", "Total tax 0.96",
            "Total 12.96", "Cash 20.00", "Change 7.04",
        ])
        #expect(draft.total == 1296)
        #expect(draft.lines.map(\.name) == ["Burger"])
    }

    @Test func thousandsInBothStyles() {
        #expect(read(["Butik", "Att betala 1 234,50"]).total == 123_450)
        #expect(read(["Mağaza", "TOPLAM *1.234,50"]).total == 123_450)
        #expect(read(["Store", "Total 1,234.50"]).total == 123_450)
    }

    @Test func gapAfterTheCommaAndQuantities() {
        let draft = read(["Manav", "2 x Elma 30, 00", "TOPLAM 30,00"])
        #expect(draft.total == 3000)
        #expect(draft.lines.map(\.name) == ["Elma"])
    }

    @Test func englishElectricityBill() {
        let draft = read([
            "City Power", "Electricity, December 2026", "Invoice date: 12 December 2026",
            "Due date: 8 January 2027", "Amount due $61.40",
        ], .bill)
        #expect(draft.merchant == "City Power")
        #expect(draft.dueDate == Self.date(2027, 1, 8))
        #expect(draft.date == Self.date(2026, 12, 12))
        #expect(draft.total == 6140)
        #expect(draft.lines.isEmpty)
    }

    @Test func swedishInvoiceWithWholeKronor() {
        let draft = read([
            "Vattenfall", "Faktura", "Förfallodatum 2027-01-31", "Att betala 1 249 kr",
        ], .bill)
        #expect(draft.dueDate == Self.date(2027, 1, 31))
        #expect(draft.total == 124_900)
        #expect(draft.currency == "SEK")
    }

    @Test func turkishWaterBill() {
        let draft = read([
            "İSKİ SU FATURASI", "Son Ödeme Tarihi", "05.01.2027", "Ödenecek Tutar 342,75 TL",
        ], .bill)
        #expect(draft.dueDate == Self.date(2027, 1, 5))
        #expect(draft.total == 34275)
        #expect(draft.currency == "TRY")
    }

    @Test func billWithoutADueDateStaysEmpty() {
        let draft = read(["Broadband Co", "Total 39.00"], .bill)
        #expect(draft.dueDate == nil)
        #expect(draft.total == 3900)
    }

    @Test func unreadablePageGivesNothing() {
        let draft = read(["~~ ##", "@@@"])
        #expect(draft == ScanDraft())
    }

    @Test func datesInManyShapes() {
        let now = Self.now
        #expect(ScanParser.day(in: "12/23/2026", now: now, past: true) == Self.date(2026, 12, 23))
        #expect(ScanParser.day(in: "25 Aralık 2026", now: now, past: true) == Self.date(2026, 12, 25))
        #expect(ScanParser.day(in: "Dec 24, 2026", now: now, past: true) == Self.date(2026, 12, 24))
        #expect(ScanParser.day(in: "31.02.2026", now: now, past: true) == nil)
        #expect(ScanParser.day(in: "24.12.2029", now: now, past: true) == nil)
    }

    @Test func shoppingNamesAreWholeWords() {
        #expect(!ScanParser.names("Eggplant", item: "egg"))
        #expect(!ScanParser.names("Tuzlu fıstık", item: "tuz"))
        #expect(!ScanParser.names("Pilav", item: "pil"))
        #expect(!ScanParser.names("Beer 33cl", item: "bee"))
        #expect(ScanParser.names("EGGS 10", item: "egg"))
        #expect(ScanParser.names("EGG", item: "eggs"))
        #expect(ScanParser.names("Tomatoes", item: "tomato"))
        #expect(ScanParser.names("YUMURTALAR", item: "yumurta"))
        #expect(ScanParser.names("SÜT 1L", item: "süt"))
        #expect(ScanParser.names("Bananer", item: "banan"))
        #expect(ScanParser.names("Oat milk 1L", item: "oat milk"))
        #expect(!ScanParser.names("Oat bread, milk", item: "oat milk"))
    }

    @Test func bareDollarKeepsTheHousesDollar() {
        let bare = read(["Shop", "Total $12.00"])
        #expect(ScanParser.currency(of: bare, house: "CAD") == "CAD")
        #expect(ScanParser.currency(of: bare, house: "MXN") == "MXN")
        #expect(ScanParser.currency(of: bare, house: "EUR") == "USD")
        let named = read(["Shop", "Total USD 12.00", "$12.00"])
        #expect(ScanParser.currency(of: named, house: "CAD") == "USD")
        #expect(ScanParser.currency(of: read(["Shop", "Total US$12.00"]), house: "AUD") == "USD")
        #expect(ScanParser.currency(of: read(["Butik", "Summa 12 kr"]), house: "NOK") == "NOK")
    }

    @Test func savingsRowsAreNotTheTotal() {
        #expect(read(["Shop", "Milk 45.00", "TOTAL 45.00", "TOTAL SAVINGS 3.40"]).total == 4500)
        #expect(read(["Shop", "TOTAL 45.00", "You saved total 3.40"]).total == 4500)
        #expect(read(["Market", "TOPLAM *45,00", "TOPLAM KAZANÇ *3,40"]).total == 4500)
        #expect(read(["Market", "TOPLAM *45,00", "TOPLAM İNDİRİMİNİZ *3,40"]).total == 4500)
        #expect(read(["Butik", "Totalt 45,00", "Totalt sparat 3,40"]).total == 4500)
        #expect(read(["Butik", "Summa 45,00", "Summa rabatter 3,40"]).total == 4500)
        #expect(read(["Shop", "Milk 45.00", "You saved 3.40", "Total 45.00"]).lines.map(\.amount) == [4500])
    }
}
