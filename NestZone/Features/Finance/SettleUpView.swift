import ComposableArchitecture
import SwiftUI
import UniformTypeIdentifiers

/// Squaring up: one card per suggested payment.
///
/// The payer's card carries what the person being paid has said about how to
/// pay them (copy the IBAN, a QR code their bank reads, a Revolut or PayPal
/// link) and "Mark as paid". The receiver's card has "Nudge" and, once the
/// payer has said they paid, "Got it". NestZone hands details to other apps and
/// never moves the money.
struct SettleUpSheet: View {
    @Bindable var store: StoreOf<SettleUpFeature>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Dependency(\.moneyPlus) private var moneyPlus
    /// The transfer a request for money is being written for.
    @State private var requesting: Transfer?

    /// Cards arrive and leave by fading under Reduce Motion, with no scale.
    private var cardTransition: AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.sectionSpacing) {
                    if store.needsPayMe {
                        payMePrompt
                    }

                    if !store.toConfirm.isEmpty {
                        VStack(spacing: Metrics.stackSpacing) {
                            ForEach(store.toConfirm) { settlement in
                                ConfirmCard(
                                    payer: store.state.name(for: settlement.fromUser),
                                    settlement: settlement,
                                    isConfirming: store.confirming.contains(settlement.id)
                                ) { store.send(.confirmTapped(settlement.id)) }
                            }
                        }
                    }

                    ForEach(store.payments) { payment in
                        PaymentCard(
                            payment: payment,
                            currency: store.currency,
                            payer: store.state.name(for: payment.transfer.from),
                            payee: store.state.name(for: payment.transfer.to),
                            isConfirmed: store.state.isConfirmed(payment)
                        ) { store.send(.undoTapped(id: payment.id)) }
                        .transition(cardTransition)
                    }

                    ForEach(store.myOpen) { transfer in
                        if transfer.from == store.currentUserID {
                            PayCard(
                                transfer: transfer,
                                currency: store.currency,
                                payee: store.state.name(for: transfer.to),
                                profile: store.profiles[transfer.to],
                                isLoadingProfile: !store.hasLoadedProfiles
                            ) { store.send(.markPaidTapped(transfer)) }
                            .transition(cardTransition)
                        } else {
                            OwedCard(
                                transfer: transfer,
                                currency: store.currency,
                                payer: store.state.name(for: transfer.from),
                                nudge: store.nudges[transfer.id],
                                onNudge: { store.send(.nudgeTapped(transfer)) },
                                onReceived: { store.send(.markReceivedTapped(transfer)) },
                                onRequest: { requesting = transfer }
                            )
                            .transition(cardTransition)
                        }
                    }

                    if store.state.isSquare, store.payments.isEmpty, store.toConfirm.isEmpty {
                        EmptyStateView(
                            title: L10n.financeAllSquareTitle,
                            message: L10n.financeAllSquareMessage,
                            symbol: "checkmark.seal",
                            isCompact: true
                        )
                    }

                    if !store.othersOpen.isEmpty {
                        others
                    }

                    if !store.state.isSquare || !store.payments.isEmpty {
                        manualEntry
                    }

                    if let error = store.inlineError {
                        Label { Text(error) } icon: { Image(systemName: "exclamationmark.circle.fill") }
                            .font(.footnote)
                            .foregroundStyle(Palette.dangerText)
                            .transition(.opacity)
                    }
                }
                .padding(Metrics.screenPadding)
            }
            .background(Backdrop(tint: theme.accent))
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(Text(L10n.financeSettleUp))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() } label: { Text(L10n.commonClose) }
                }
            }
            .task { await store.send(.task).finish() }
            .sheet(item: $requesting) { transfer in
                AmountEntrySheet(
                    title: L10n.mpRequestMoney, currency: store.currency,
                    initialAmount: transfer.amount, askNote: true, confirm: L10n.mpSend
                ) { amount, note in
                    try await moneyPlus.requestPayment(
                        store.homeID, transfer.from, amount, store.currency, note
                    )
                }
            }
            // Felt on the person's own taps only: a payment somebody else
            // records arrives silently.
            .sensoryFeedback(.success, trigger: store.paidTaps)
            .sensoryFeedback(.success, trigger: store.confirmTaps)
            .animation(Motion.spring, value: store.payments)
            .animation(Motion.spring, value: store.myOpen)
            .animation(Motion.spring, value: store.toConfirm)
            .animation(Motion.fade, value: store.inlineError)
            .hostedSheet(item: $store.scope(state: \.payMe, action: \.payMe)) { page in
                NavigationStack { PaymentProfileView(store: page, isSheet: true) }
            }
        }
    }

    // MARK: - Pieces

    private var payMePrompt: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Label { Text(L10n.moneyPayMePromptTitle).font(.headline) } icon: {
                    Image(systemName: "banknote").foregroundStyle(.accentText)
                }
                Text(L10n.moneyPayMePromptText)
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
                SecondaryButton(L10n.moneyPayMeAdd, symbol: "plus") { store.send(.payMeTapped) }
            }
        }
    }

    private var others: some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(L10n.moneyOthersTitle, symbol: "person.2")
            GlassList {
                ForEach(store.othersOpen) { transfer in
                    Button { store.send(.suggestionTapped(transfer)) } label: {
                        HStack(spacing: 10) {
                            Avatar(
                                initials: initials(transfer.from), seed: transfer.from.rawValue,
                                size: 28, viewable: false
                            )
                            Image(systemName: "arrow.right")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Palette.accessory)
                            Avatar(
                                initials: initials(transfer.to), seed: transfer.to.rawValue,
                                size: 28, viewable: false
                            )
                            Text(L10n.financeTransferLine(
                                store.state.name(for: transfer.from),
                                store.state.name(for: transfer.to)
                            ))
                            .font(.subheadline)
                            .lineLimit(1)
                            Spacer(minLength: 4)
                            Text(Money.text(transfer.amount, currency: store.currency))
                                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                .monospacedDigit()
                        }
                        .padding(.horizontal, Metrics.cardPadding)
                        .padding(.vertical, 10)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.pressable)
                    .glassCard(cornerRadius: Metrics.tightRadius)
                }
            }
        }
    }

    private var manualEntry: some View {
        GlassCard {
            VStack(spacing: 14) {
                Button {
                    store.send(.binding(.set(\.isManualOpen, !store.isManualOpen)))
                } label: {
                    HStack {
                        Label { Text(L10n.moneyElseTitle) } icon: { Image(systemName: "plus.circle") }
                            .font(.subheadline.weight(.medium))
                        Spacer(minLength: 8)
                        // A different glyph rather than a turn: nothing moves
                        // under Reduce Motion.
                        Image(systemName: store.isManualOpen ? "chevron.up" : "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Palette.accessory)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isButton)

                if store.isManualOpen {
                    HStack(spacing: 10) {
                        Picker(selection: $store.from) {
                            Text(L10n.financeNobody).tag(UserID?.none)
                            ForEach(store.members) { member in
                                Text(store.state.name(for: member.id)).tag(UserID?.some(member.id))
                            }
                        } label: { Text(L10n.financeFromLabel) }
                        .frame(maxWidth: .infinity)

                        Button { store.send(.swapTapped) } label: {
                            Image(systemName: "arrow.left.arrow.right")
                                .font(.footnote.weight(.semibold))
                                .frame(width: 34, height: 34)
                                .contentShape(.circle)
                        }
                        .buttonStyle(.pressable)
                        .accessibilityLabel(Text(L10n.financeSwapDirection))

                        Picker(selection: $store.to) {
                            Text(L10n.financeNobody).tag(UserID?.none)
                            ForEach(store.members) { member in
                                Text(store.state.name(for: member.id)).tag(UserID?.some(member.id))
                            }
                        } label: { Text(L10n.financeToLabel) }
                        .frame(maxWidth: .infinity)
                    }

                    AmountField(currency: store.currency, text: $store.amountText, isCompact: true)

                    TextField(text: $store.note) { Text(L10n.financeNotePlaceholder) }
                        .font(.subheadline)

                    PrimaryButton(
                        L10n.financeRecordPayment,
                        symbol: "checkmark.circle",
                        isLoading: store.isSubmitting
                    ) { store.send(.recordManualTapped) }
                    .disabled(!store.canSubmitManual)
                    .transition(.opacity)
                }
            }
            .animation(Motion.spring, value: store.isManualOpen)
        }
    }

    private func initials(_ id: UserID) -> String {
        User.initials(from: store.state.name(for: id))
    }
}

// MARK: - Cards

/// "You → Ayşe · ₺120", with how to pay her and the tap that records it.
private struct PayCard: View {
    let transfer: Transfer
    let currency: String
    let payee: String
    let profile: PaymentProfile?
    let isLoadingProfile: Bool
    let onPaid: () -> Void

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                CardHeader(
                    title: L10n.financeYouOwePerson(payee),
                    amount: transfer.amount,
                    currency: currency,
                    from: transfer.from, to: transfer.to,
                    fromName: String(localized: L10n.financeYou), toName: payee
                )

                if let profile, !profile.isEmpty {
                    PayOptions(profile: profile, transfer: transfer, currency: currency, payee: payee)
                } else if !isLoadingProfile {
                    Label { Text(L10n.moneyNoPayInfo(payee)) } icon: { Image(systemName: "info.circle") }
                        .font(.footnote)
                        .foregroundStyle(.secondaryText)
                }

                PrimaryButton(L10n.moneyMarkPaid, symbol: "checkmark.circle", action: onPaid)
            }
        }
    }
}

/// "Ayşe → you · ₺120", with the nudge and the way to say it was paid in cash.
private struct OwedCard: View {
    let transfer: Transfer
    let currency: String
    let payer: String
    let nudge: SettleUpFeature.Nudge?
    let onNudge: () -> Void
    let onReceived: () -> Void
    let onRequest: () -> Void

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                CardHeader(
                    title: L10n.financePersonOwesYou(payer),
                    amount: transfer.amount,
                    currency: currency,
                    from: transfer.from, to: transfer.to,
                    fromName: payer, toName: String(localized: L10n.financeYou)
                )

                HStack(spacing: 10) {
                    nudgeButton
                    Button(action: onReceived) {
                        Label { Text(L10n.moneyMarkReceived) } icon: { Image(systemName: "checkmark") }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.glass)
                }

                Button(action: onRequest) {
                    Label { Text(L10n.mpRequestMoney) } icon: { Image(systemName: "paperplane") }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.glass)
            }
        }
    }

    @ViewBuilder
    private var nudgeButton: some View {
        let state = nudge
        Button(action: onNudge) {
            Label {
                Text(nudgeTitle)
            } icon: {
                Image(systemName: state == .sent ? "checkmark" : "hand.point.right")
                    .contentTransition(.symbolEffect(.replace))
            }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.glass)
        .disabled(state == .sending || state == .sent || state == .tooSoon || state == .nothingOwed)
    }

    private var nudgeTitle: LocalizedStringResource {
        switch nudge {
        case .sent: L10n.moneyNudgeSent
        case .tooSoon: L10n.moneyNudgeTooSoon
        case .nothingOwed: L10n.moneyNudgeNothing
        case .sending, nil: L10n.moneyNudge
        }
    }
}

/// A payment made in this sitting: a stamp, a few seconds to take it back,
/// then what the other side has said.
private struct PaymentCard: View {
    let payment: SettleUpFeature.Payment
    let currency: String
    let payer: String
    let payee: String
    let isConfirmed: Bool
    let onUndo: () -> Void

    var body: some View {
        GlassCard(tint: Palette.success.opacity(0.1)) {
            HStack(spacing: 14) {
                PaidStamp(isConfirmed: isConfirmed)

                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.financeTransferLine(payer, payee))
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    // Money is data: no bounce, it simply reads.
                    MoneyText(payment.transfer.amount, currency: currency)
                        .font(.system(.title3, design: .rounded, weight: .bold))
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
                Spacer(minLength: 4)

                if payment.phase == .undoable {
                    Button(action: onUndo) {
                        Text(L10n.commonUndo)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12)
                            .frame(minHeight: Metrics.minTapTarget)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.pressable)
                    .transition(.opacity)
                }
            }
        }
        // Contained, not combined: Undo has to stay a control of its own.
        .accessibilityElement(children: .contain)
        .animation(Motion.fade, value: payment.phase)
    }

    private var status: LocalizedStringResource {
        switch payment.kind {
        case .received: L10n.moneyYouGotIt
        case .other: L10n.moneyRecorded
        case .paid: isConfirmed ? L10n.moneyConfirmed(payee) : L10n.moneyWaitingFor(payee)
        }
    }
}

/// "Ayşe says she paid you ₺120", with the one tap that answers it.
private struct ConfirmCard: View {
    let payer: String
    let settlement: Settlement
    let isConfirming: Bool
    let onConfirm: () -> Void

    var body: some View {
        GlassCard(tint: Palette.warning.opacity(0.1)) {
            VStack(alignment: .leading, spacing: 10) {
                Label { Text(L10n.moneySaysPaid(payer)).font(.subheadline.weight(.medium)) } icon: {
                    Image(systemName: "bell.badge").foregroundStyle(Palette.warning)
                }
                MoneyText(settlement.amount, currency: settlement.currency)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                PrimaryButton(L10n.moneyGotIt, symbol: "checkmark", isLoading: isConfirming, action: onConfirm)
                    .disabled(isConfirming)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct CardHeader: View {
    let title: LocalizedStringResource
    let amount: Int
    let currency: String
    let from: UserID
    let to: UserID
    let fromName: String
    let toName: String

    var body: some View {
        HStack(spacing: 10) {
            // Not tappable here: the card's buttons are the actions.
            Avatar(initials: User.initials(from: fromName), seed: from.rawValue, size: 34, viewable: false)
            Image(systemName: "arrow.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(Palette.accessory)
            Avatar(initials: User.initials(from: toName), seed: to.rawValue, size: 34, viewable: false)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                MoneyText(amount, currency: currency)
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(Money.text(amount, currency: currency)))
    }
}

// MARK: - How to pay

/// What the person being paid has said, as things to tap. Everything here
/// hands the payer to another app; none of it moves money.
private struct PayOptions: View {
    let profile: PaymentProfile
    let transfer: Transfer
    let currency: String
    let payee: String

    @State private var copied: String?
    @State private var copies = 0
    @State private var showsQR = false

    private var qrPayload: String? {
        guard let iban = profile.iban, let holder = profile.accountHolder else { return nil }
        return PaymentLinks.epcPayload(
            iban: iban, holder: holder, amountMinor: transfer.amount,
            currency: currency, reference: String(localized: L10n.moneyTransferReference)
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.moneyHowToPay)
                .font(.caption)
                .foregroundStyle(.secondaryText)

            if let iban = profile.iban {
                VStack(alignment: .leading, spacing: 6) {
                    if let holder = profile.accountHolder {
                        Text(holder).font(.subheadline.weight(.medium))
                    }
                    Text(PaymentDetail.spacedIBAN(iban))
                        .font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled)
                    HStack(spacing: 8) {
                        optionButton(
                            copied == "iban" ? L10n.moneyCopied : L10n.moneyCopyIban,
                            symbol: copied == "iban" ? "checkmark" : "doc.on.doc"
                        ) { copy(iban, key: "iban") }
                        if qrPayload != nil {
                            optionButton(
                                showsQR ? L10n.moneyHideQr : L10n.moneyShowQr, symbol: "qrcode"
                            ) { withAnimation(Motion.spring) { showsQR.toggle() } }
                        }
                    }
                    if showsQR, let payload = qrPayload {
                        VStack(spacing: 6) {
                            QRCodeView(text: payload)
                                .frame(maxWidth: 220)
                            Text(L10n.moneyQrHint)
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                        }
                        .frame(maxWidth: .infinity)
                        .transition(.opacity)
                    }
                }
            }

            FlowLayout(spacing: 8, lineSpacing: 8) {
                if let handle = profile.revolut, let url = PaymentLinks.revolutURL(handle) {
                    Link(destination: url) { pill(L10n.moneyOpenRevolut, symbol: "arrow.up.right") }
                        .buttonStyle(.glass)
                }
                if let name = profile.paypal,
                   let url = PaymentLinks.paypalURL(name, amountMinor: transfer.amount, currency: currency) {
                    Link(destination: url) { pill(L10n.moneyOpenPaypal, symbol: "arrow.up.right") }
                        .buttonStyle(.glass)
                }
                if let number = profile.swish {
                    optionButton(
                        copied == "swish" ? L10n.moneyCopied : L10n.moneyCopySwish,
                        symbol: copied == "swish" ? "checkmark" : "doc.on.doc"
                    ) { copy(number, key: "swish") }
                    if let url = PaymentLinks.swishApp {
                        Link(destination: url) { pill(L10n.moneyOpenSwish, symbol: "arrow.up.right") }
                            .buttonStyle(.glass)
                    }
                }
            }
        }
        .sensoryFeedback(.success, trigger: copies)
    }

    private func copy(_ text: String, key: String) {
        // Local to this phone and gone in two minutes: an account number is
        // not something to leave on a clipboard other devices can read.
        UIPasteboard.general.setItems(
            [[UTType.plainText.identifier: text]],
            options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)]
        )
        copies += 1
        withAnimation(Motion.fade) { copied = key }
        Task {
            try? await Task.sleep(for: .seconds(2))
            if copied == key { withAnimation(Motion.fade) { copied = nil } }
        }
    }

    private func optionButton(
        _ title: LocalizedStringResource,
        symbol: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) { pill(title, symbol: symbol) }
            .buttonStyle(.glass)
    }

    private func pill(_ title: LocalizedStringResource, symbol: String) -> some View {
        Label { Text(title) } icon: { Image(systemName: symbol) }
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 4)
            .frame(minHeight: 34)
            .contentShape(.rect)
    }
}

// MARK: - The stamp

/// The seal that lands when a payment is marked. The same stamp the balance
/// card slams down when the house is square, smaller and shorter: a transform
/// and a ring for half a second, then still. Reduce Motion fades it in.
private struct PaidStamp: View {
    let isConfirmed: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false

    fileprivate struct Frame {
        var scale: CGFloat = 1
        var angle: Double = 0
        var opacity: Double = 1
        var ringScale: CGFloat = 1
        var ringOpacity: Double = 0
    }

    var body: some View {
        Group {
            if reduceMotion {
                SealView(isConfirmed: isConfirmed, frame: Frame())
                    .opacity(landed ? 1 : 0)
                    .animation(.easeOut(duration: 0.3), value: landed)
            } else {
                Color.clear.frame(width: 46, height: 46)
                    .keyframeAnimator(initialValue: Frame(scale: 0, angle: -12, opacity: 0), trigger: landed) { _, frame in
                        SealView(isConfirmed: isConfirmed, frame: frame)
                    } keyframes: { _ in
                        KeyframeTrack(\.scale) {
                            MoveKeyframe(2.2)
                            CubicKeyframe(0.9, duration: 0.12)
                            CubicKeyframe(1.05, duration: 0.09)
                            CubicKeyframe(1, duration: 0.08)
                        }
                        KeyframeTrack(\.angle) {
                            MoveKeyframe(-12)
                            CubicKeyframe(4, duration: 0.12)
                            CubicKeyframe(0, duration: 0.17)
                        }
                        KeyframeTrack(\.opacity) {
                            MoveKeyframe(0)
                            LinearKeyframe(1, duration: 0.08)
                        }
                        KeyframeTrack(\.ringScale) {
                            MoveKeyframe(1)
                            CubicKeyframe(2.2, duration: 0.45)
                        }
                        KeyframeTrack(\.ringOpacity) {
                            MoveKeyframe(0.5)
                            CubicKeyframe(0, duration: 0.45)
                        }
                    }
            }
        }
        .frame(width: 46, height: 46)
        .onAppear { landed = true }
        .accessibilityHidden(true)
    }
}

private struct SealView: View {
    let isConfirmed: Bool
    let frame: PaidStamp.Frame

    var body: some View {
        ZStack {
            Circle()
                .stroke(Palette.success, lineWidth: 2.5)
                .scaleEffect(frame.ringScale)
                .opacity(frame.ringOpacity)
            ZStack {
                Image(systemName: isConfirmed ? "checkmark.seal.fill" : "seal.fill")
                    .font(.system(size: 42))
                    .foregroundStyle(isConfirmed ? Palette.success : Palette.success.opacity(0.7))
                    .contentTransition(.symbolEffect(.replace))
                Image(systemName: "checkmark")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(.white)
                    .opacity(isConfirmed ? 0 : 1)
            }
            .scaleEffect(frame.scale)
            .rotationEffect(.degrees(frame.angle))
            .opacity(frame.opacity)
        }
    }
}
