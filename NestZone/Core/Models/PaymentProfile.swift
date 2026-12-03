import Foundation

/// "How to pay me": what a housemate needs to send a person money in their
/// own banking app. NestZone never holds or moves money and keeps no card
/// data; everything here is information handed to another app.
///
/// One row per person, not per house (`convex/paymentProfiles.ts`).
public struct PaymentProfile: Codable, Hashable, Sendable {
    public var userID: UserID
    public var iban: String?
    public var accountHolder: String?
    public var revolut: String?
    public var swish: String?
    public var paypal: String?

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case iban
        case accountHolder = "account_holder"
        case revolut, swish, paypal
    }

    public init(
        userID: UserID,
        iban: String? = nil,
        accountHolder: String? = nil,
        revolut: String? = nil,
        swish: String? = nil,
        paypal: String? = nil
    ) {
        self.userID = userID
        self.iban = iban
        self.accountHolder = accountHolder
        self.revolut = revolut
        self.swish = swish
        self.paypal = paypal
    }

    /// Whether there is anything to offer a payer.
    public var isEmpty: Bool {
        [iban, revolut, swish, paypal].allSatisfy { ($0 ?? "").isEmpty }
    }
}

/// Validation that matches the server's (`paymentProfiles.ts`) so a field can
/// say what is wrong while it is typed, instead of after a round trip.
public enum PaymentDetail {

    /// ISO 13616: two letters, two check digits, then 11 to 30 letters and
    /// digits, whose mod-97 is 1. Returns the compact upper-case form.
    public static func normaliseIBAN(_ raw: String) -> String? {
        let iban = raw.filter { !$0.isWhitespace && $0 != "-" }.uppercased()
        guard iban.count >= 15, iban.count <= 34 else { return nil }
        let chars = Array(iban)
        guard chars[0].isASCIILetter, chars[1].isASCIILetter,
              chars[2].isNumber, chars[3].isNumber,
              chars.allSatisfy({ $0.isASCIILetter || $0.isASCIIDigit }) else { return nil }
        let moved = chars[4...] + chars[..<4]
        var rest = 0
        for ch in moved {
            let digits = ch.isASCIILetter
                ? String((ch.asciiValue ?? 65) - 55)
                : String(ch)
            for d in digits { rest = (rest * 10 + (d.wholeNumberValue ?? 0)) % 97 }
        }
        return rest == 1 ? iban : nil
    }

    /// An IBAN in blocks of four, for reading aloud and for the screen.
    public static func spacedIBAN(_ iban: String) -> String {
        var out = ""
        for (i, ch) in iban.enumerated() {
            if i > 0, i % 4 == 0 { out.append(" ") }
            out.append(ch)
        }
        return out
    }

    /// Whether free text might carry a card or account number.
    static func carriesNumber(_ text: String) -> Bool {
        let compact = text.filter { !$0.isWhitespace && $0 != "-" }
        if !compact.isEmpty, compact.allSatisfy(\.isASCIIDigit) { return true }
        var run = 0
        for ch in compact {
            run = ch.isASCIIDigit ? run + 1 : 0
            if run >= 12 { return true }
        }
        return false
    }

    public static func normaliseRevolut(_ raw: String) -> String? {
        var h = raw.trimmingCharacters(in: .whitespaces).lowercased()
        for prefix in ["https://", "http://"] where h.hasPrefix(prefix) { h.removeFirst(prefix.count) }
        for prefix in ["www.revolut.me/", "revolut.me/"] where h.hasPrefix(prefix) { h.removeFirst(prefix.count) }
        if h.hasPrefix("@") { h.removeFirst() }
        while h.hasSuffix("/") { h.removeLast() }
        guard (3...32).contains(h.count), let first = h.first,
              first.isASCIILetter || first.isASCIIDigit,
              h.allSatisfy({ $0.isASCIILetter || $0.isASCIIDigit || "._-".contains($0) }),
              !carriesNumber(h) else { return nil }
        return h
    }

    public static func normalisePayPal(_ raw: String) -> String? {
        var n = raw.trimmingCharacters(in: .whitespaces)
        for prefix in ["https://", "http://"] where n.lowercased().hasPrefix(prefix) { n.removeFirst(prefix.count) }
        for prefix in ["www.paypal.me/", "paypal.me/"] where n.lowercased().hasPrefix(prefix) {
            n.removeFirst(prefix.count)
        }
        if n.hasPrefix("@") { n.removeFirst() }
        if let slash = n.firstIndex(of: "/") { n = String(n[..<slash]) }
        guard (1...20).contains(n.count),
              n.allSatisfy({ $0.isASCIILetter || $0.isASCIIDigit }),
              !carriesNumber(n) else { return nil }
        return n
    }

    /// A Swedish mobile (07X XXX XX XX, also written +46 7...) or a business
    /// Swish number (123 XXX XX XX), stored as 07XXXXXXXX / 123XXXXXXX.
    public static func normaliseSwish(_ raw: String) -> String? {
        var n = raw.filter { !$0.isWhitespace && !"-()".contains($0) }
        if n.hasPrefix("+46") { n = "0" + n.dropFirst(3) }
        else if n.hasPrefix("0046") { n = "0" + n.dropFirst(4) }
        else if n.count == 11, n.hasPrefix("467") { n = "0" + n.dropFirst(2) }
        guard n.allSatisfy(\.isASCIIDigit) else { return nil }
        if n.count == 10, n.hasPrefix("07") { return n }
        if n.count == 10, n.hasPrefix("123") { return n }
        return nil
    }

    /// A name, never a number.
    public static func cleanHolder(_ raw: String) -> String? {
        let name = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !name.isEmpty, name.count <= 70, !carriesNumber(name) else { return nil }
        // Counted the way the server counts: spaces and dashes are not a gap.
        var run = 0
        for ch in name where !ch.isWhitespace && ch != "-" {
            run = ch.isASCIIDigit ? run + 1 : 0
            if run >= 6 { return nil }
        }
        return name
    }

    /// Which field a server `INVALID_PAYMENT_DETAIL` named.
    public enum Field: String, Sendable, CaseIterable {
        case iban, accountHolder, revolut, swish, paypal
    }
}

private extension Character {
    var isASCIILetter: Bool { isASCII && isLetter }
    var isASCIIDigit: Bool { isASCII && isNumber }
}

// MARK: - Handing it to another app

/// The shapes other apps read. Only formats that are public standards.
public enum PaymentLinks {

    /// An EPC QR code ("GiroCode", EPC069-12 v002, UTF-8, SEPA credit
    /// transfer): the payer scans it in their banking app and IBAN, name,
    /// amount and text arrive filled in. Euro only, by the standard. Nil
    /// when the standard cannot carry it (not EUR, no holder, absurd amount).
    public static func epcPayload(
        iban: String,
        holder: String,
        amountMinor: Int,
        currency: String,
        reference: String
    ) -> String? {
        guard currency.uppercased() == "EUR",
              (1...99_999_999_999).contains(amountMinor),
              let iban = PaymentDetail.normaliseIBAN(iban) else { return nil }
        let name = String(holder.trimmingCharacters(in: .whitespacesAndNewlines).prefix(70))
        guard !name.isEmpty else { return nil }
        let euros = amountMinor / 100, cents = amountMinor % 100
        let amount = "EUR\(euros).\(cents < 10 ? "0" : "")\(cents)"
        let text = String(reference.replacingOccurrences(of: "\n", with: " ").prefix(140))
        // Service tag, version, charset, identification, BIC (optional in
        // v002), name, IBAN, amount, purpose, structured ref, text, info.
        return ["BCD", "002", "1", "SCT", "", name, iban, amount, "", "", text, ""]
            .joined(separator: "\n")
    }

    /// `https://revolut.me/<handle>`: the payer types the amount there.
    public static func revolutURL(_ handle: String) -> URL? {
        URL(string: "https://revolut.me/\(handle)")
    }

    /// `https://paypal.me/<name>/<amount><CUR>` opens PayPal pre-filled.
    public static func paypalURL(_ name: String, amountMinor: Int, currency: String) -> URL? {
        let value = Money.decimal(amountMinor, currency: currency)
        let text = NSDecimalNumber(decimal: value).stringValue
        return URL(string: "https://paypal.me/\(name)/\(text)\(currency.uppercased())")
    }

    /// The Swish app, opened. No amount: the prefilled formats could not be
    /// checked against Swish's published manual, so the number is copied
    /// and the amount typed there.
    public static let swishApp = URL(string: "swish://")
}
