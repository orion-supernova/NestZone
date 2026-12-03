import ComposableArchitecture
import SwiftUI

/// A small sheet that asks for a number and an optional note: "Request money"
/// from a balance, and "Paid a different amount" on a request. The write is the
/// caller's closure; this only holds the form and what went wrong.
struct AmountEntrySheet: View {
    let title: LocalizedStringResource
    let currency: String
    let initialAmount: Int
    let askNote: Bool
    let confirm: LocalizedStringResource
    /// Throws what the person should read. The sheet closes when it returns.
    let onSubmit: (Int, String?) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var text = ""
    @State private var note = ""
    @State private var isSending = false
    @State private var error: String?
    @FocusState private var focused: Bool

    private var minor: Int { Money.parse(text, currency: currency) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text(Money.symbol(for: currency) ?? currency).foregroundStyle(.secondaryText)
                        TextField(String(localized: L10n.financeAmountLabel), text: $text)
                            .keyboardType(.decimalPad)
                            .font(.system(.title2, design: .rounded, weight: .semibold))
                            .monospacedDigit()
                            .focused($focused)
                    }
                    if askNote {
                        TextField(String(localized: L10n.mpRequestNote), text: $note)
                    }
                } footer: {
                    if let error { Text(error).foregroundStyle(Palette.dangerText) }
                }
            }
            .navigationTitle(Text(title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: L10n.commonCancel)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: confirm)) { submit() }
                        .disabled(minor <= 0 || isSending)
                }
            }
            .onAppear {
                text = Money.editableText(initialAmount, currency: currency)
                focused = true
            }
        }
        .presentationDetents([.medium])
    }

    private func submit() {
        isSending = true
        error = nil
        let amount = minor
        let words = note
        Task {
            do {
                try await onSubmit(amount, words.isEmpty ? nil : words)
                dismiss()
            } catch {
                self.error = AppError(error).errorDescription
                isSending = false
            }
        }
    }
}

/// The chat message that is a request for money: the amount, the note, what has
/// been paid, and the one or two things this person can do about it. Draws the
/// message's own words until the request has been read, and for ever if it
/// cannot be (a request in a house the phone no longer sees).
struct PaymentRequestCard: View {
    let requestID: PaymentRequestID
    let fallbackText: String
    let me: UserID?
    let isMine: Bool

    @Dependency(\.moneyPlus) private var moneyPlus
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var read = LiveRead<PaymentRequest?>()
    /// What this person has just done, drawn until the server's answer agrees.
    @State private var optimisticStatus: PaymentRequestStatus?
    @State private var failure: String?
    @State private var partial = false
    @State private var stamps = 0

    /// What was read, else what the last card for this request read: chat cells
    /// are lazy, and a cell coming back should not flash its text first.
    private var request: PaymentRequest? { (read.value ?? nil) ?? PaymentRequestCache.items[requestID] }

    var body: some View {
        Group {
            if let request {
                card(request)
            } else {
                Text(fallbackText).font(.subheadline)
                    .foregroundStyle(isMine ? theme.onAccent : Color.primary)
            }
        }
        .task(id: requestID) { await read.run { moneyPlus.paymentRequest(requestID) } }
        .onChange(of: read.value ?? nil) { old, new in
            // The server has answered: what it says replaces what was assumed.
            if let new { PaymentRequestCache.store(new) }
            if old?.status != new?.status || old?.paidAmount != new?.paidAmount { optimisticStatus = nil }
            if new?.status == .paid, old?.status != .paid { stamps += 1 }
        }
        .sheet(isPresented: $partial) {
            if let request {
                AmountEntrySheet(
                    title: L10n.mpPartPayment, currency: request.currency,
                    initialAmount: request.remaining, askNote: false, confirm: L10n.mpMarkPaid
                ) { amount, _ in
                    try await moneyPlus.markRequestPaid(request.id, min(amount, request.remaining))
                }
            }
        }
    }

    private func card(_ request: PaymentRequest) -> some View {
        let status = optimisticStatus ?? request.status
        let asker = request.fromUser == me
        let ink: Color = isMine ? theme.onAccent : .primary
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.left.arrow.right.circle.fill")
                Text(asker ? L10n.mpYouAsked : L10n.mpAsksYou).font(.caption.weight(.semibold))
            }
            .foregroundStyle(ink.opacity(0.8))

            Text(Money.text(request.amount, currency: request.currency))
                .font(.system(.title2, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(ink)
                .strikethrough(status == .cancelled)

            if let note = request.note, !note.isEmpty {
                Text(note).font(.footnote).foregroundStyle(ink.opacity(0.85))
            }

            switch status {
            case .open:
                if request.paidAmount > 0 {
                    Text(L10n.mpPaidOf(
                        Money.text(request.paidAmount, currency: request.currency),
                        Money.text(request.amount, currency: request.currency)
                    ))
                    .font(.caption.weight(.medium)).monospacedDigit().foregroundStyle(ink.opacity(0.85))
                    Text(L10n.mpLeft(Money.text(request.remaining, currency: request.currency)))
                        .font(.caption).monospacedDigit().foregroundStyle(ink.opacity(0.7))
                }
                actions(request, asker: asker)
            case .paid:
                stamp(Image(systemName: "checkmark.seal.fill"), L10n.mpPaid, ink)
            case .cancelled:
                stamp(Image(systemName: "xmark.circle"), L10n.mpCancelled, ink)
            }

            if let failure {
                Text(failure).font(.caption).foregroundStyle(Palette.dangerText)
            }
        }
        .frame(minWidth: 200, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private func stamp(_ glyph: Image, _ title: LocalizedStringResource, _ ink: Color) -> some View {
        Label { Text(title) } icon: { glyph }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(ink)
            .symbolEffect(.bounce, options: .nonRepeating, value: reduceMotion ? 0 : stamps)
    }

    @ViewBuilder
    private func actions(_ request: PaymentRequest, asker: Bool) -> some View {
        HStack(spacing: 8) {
            Button { markPaid(request, amount: request.remaining) } label: {
                Text(asker ? L10n.mpGotIt : L10n.mpMarkPaid)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(isMine ? theme.onAccent : theme.accent)
                    .padding(.horizontal, 12)
                    .frame(minHeight: Metrics.minTapTarget)
            }
            .buttonStyle(.glass)
            .tint(isMine ? theme.onAccent : theme.accent)
            if asker {
                Button { cancel(request) } label: {
                    Text(L10n.commonCancel).font(.footnote.weight(.semibold))
                        .padding(.horizontal, 8)
                        .frame(minHeight: Metrics.minTapTarget)
                }
                .buttonStyle(.glass)
            } else {
                Button { partial = true } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                }
                .buttonStyle(.glass)
                .accessibilityLabel(Text(L10n.mpPartPayment))
            }
        }
    }

    // The write is optimistic and owns its rollback: a refused one changed
    // nothing on the server, so no push is coming to put the card back.
    private func markPaid(_ request: PaymentRequest, amount: Int?) {
        failure = nil
        optimisticStatus = .paid
        let id = request.id
        Task {
            do { try await moneyPlus.markRequestPaid(id, amount) } catch {
                optimisticStatus = nil
                failure = AppError(error).errorDescription
            }
        }
    }

    private func cancel(_ request: PaymentRequest) {
        failure = nil
        optimisticStatus = .cancelled
        let id = request.id
        Task {
            do { try await moneyPlus.cancelRequest(id) } catch {
                optimisticStatus = nil
                failure = AppError(error).errorDescription
            }
        }
    }
}

/// A request opened from a push, over Money.
struct PaymentRequestSheet: View {
    let requestID: PaymentRequestID
    let me: UserID?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                GlassCard {
                    PaymentRequestCard(requestID: requestID, fallbackText: "", me: me, isMine: false)
                }
                .padding(Metrics.screenPadding)
            }
            .navigationTitle(Text(L10n.mpRequestTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: L10n.commonDone)) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

/// The requests already read, so a chat cell that scrolls back in draws its
/// card at once. Small and in memory: the live read corrects it a moment later.
@MainActor
enum PaymentRequestCache {
    private(set) static var items: [PaymentRequestID: PaymentRequest] = [:]

    static func store(_ request: PaymentRequest) {
        if items.count > 200 { items.removeAll() }
        items[request.id] = request
    }
}
