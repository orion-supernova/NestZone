import ComposableArchitecture
import SwiftUI

/// "Check it over": what was read, on the honey card; who each line is for;
/// what that comes to; and one button to add it.
struct ScanReviewView: View {
    @Bindable var store: StoreOf<ScanFeature>

    @Environment(\.theme) private var theme
    @State private var showsMore = false
    /// Your own taps on a line, for the tick.
    @State private var taps = 0
    @State private var saves = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let expense = store.scope(state: \.expense, action: \.expense) {
                        ScanExpenseReview(
                            scan: store, store: expense, taps: $taps, showMore: { showsMore = true }
                        )
                    } else if let bill = store.scope(state: \.bill, action: \.bill) {
                        ScanBillReview(scan: store, store: bill, showMore: { showsMore = true })
                    }
                }
                .padding(Metrics.screenPadding)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(PlacePalette.honeyGround, ignoresSafeAreaEdges: .all)
            .safeAreaInset(edge: .bottom) { bar }
            .navigationTitle(Text(L10n.scanReviewTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { store.send(.closeTapped) } label: { Text(L10n.commonCancel) }
                        .disabled(store.isSaving)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: taps)
        .sensoryFeedback(.impact(weight: .medium), trigger: saves)
        .sheet(isPresented: $showsMore) {
            if let expense = store.scope(state: \.expense, action: \.expense) {
                ExpenseComposerSheet(store: expense)
            } else if let bill = store.scope(state: \.bill, action: \.bill) {
                BillComposerSheet(store: bill)
            }
        }
    }

    private var partlySaved: Bool {
        store.expense?.partlySaved == true || store.bill?.partlySaved == true
    }

    /// Why "Add it" is off, when it is something the person can put right.
    private var blocker: LocalizedStringResource? {
        guard !partlySaved, !store.isSaving, !store.canAdd else { return nil }
        if let expense = store.expense {
            if expense.hasAssignedItems, !store.state.linesAreAssignable { return L10n.scanLinesOver }
            if expense.amountMinor <= 0 || expense.title.allSatisfy(\.isWhitespace) { return L10n.scanNeedFields }
        } else if let bill = store.bill,
                  bill.amountMinor <= 0 || bill.title.allSatisfy(\.isWhitespace) {
            return L10n.scanNeedFields
        }
        return nil
    }

    private var bar: some View {
        VStack(spacing: 8) {
            if let blocker {
                ScanNote(text: blocker)
            }
            buttons
        }
        .padding(.horizontal, Metrics.screenPadding)
        .padding(.vertical, 10)
        .background(PlacePalette.honeyGround)
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            if partlySaved {
                PrimaryButton(L10n.commonDone, symbol: "checkmark") { store.send(.doneTapped) }
            } else {
                Button { store.send(.retakeTapped) } label: {
                    Text(L10n.scanRetake)
                        .font(.headline)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 54)
                        .background(Color.primary.opacity(0.1), in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.pressable)
                .disabled(store.isSaving)

                PrimaryButton(L10n.scanAdd, symbol: "checkmark", isLoading: store.isSaving) {
                    saves += 1
                    store.send(.addTapped)
                }
                .disabled(!store.canAdd)
            }
        }
    }
}

// MARK: - Receipt

private struct ScanExpenseReview: View {
    let scan: StoreOf<ScanFeature>
    @Bindable var store: StoreOf<ExpenseComposerFeature>
    @Binding var taps: Int
    let showMore: () -> Void

    var body: some View {
        ScanHeadline(
            picture: scan.picture, read: scan.draft, nameLabel: L10n.scanShop,
            title: $store.title, amount: $store.amountText, currency: store.currency
        ) {
            DatePicker(selection: $store.spentAt, in: ...Date.now, displayedComponents: .date) {
                Text(L10n.scanDate).font(.subheadline.weight(.semibold))
            }
            if scan.draft != nil, scan.draft?.date == nil {
                ScanNote(text: L10n.scanDateUnread)
            }
        }

        ScanCard {
            HStack {
                Text(L10n.mpPaidBy).font(.subheadline.weight(.semibold))
                Spacer()
                Picker(selection: $store.paidBy) {
                    ForEach(store.orderedMembers) { member in
                        Text(member.id == store.currentUserID ? String(localized: L10n.financeYou) : member.displayName)
                            .tag(member.id)
                    }
                } label: {
                    Text(L10n.mpPaidBy)
                }
                .tint(.primary)
            }
            HStack {
                Text(L10n.scanCategory).font(.subheadline.weight(.semibold))
                Spacer()
                Picker(selection: $store.category) {
                    ForEach(SpendCategory.allCases) { category in
                        Label { Text(category.title) } icon: { Image(systemName: category.symbol) }
                            .tag(category)
                    }
                } label: {
                    Text(L10n.scanCategory)
                }
                .tint(.primary)
            }
        }

        if !store.items.isEmpty { lines }

        if let me = store.currentUserID, store.amountMinor > 0 {
            tiles(me: me)
        }

        if let error = store.inlineError {
            ScanNote(text: error, isError: true)
        }

        if !scan.state.bought.isEmpty { tick }

        Button(action: showMore) {
            Text(L10n.scanMore)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .foregroundStyle(.accentText)
    }

    private var lines: some View {
        let assignable = scan.state.linesAreAssignable
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(L10n.scanWhoFor).displayFont(.title3)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if assignable {
                    Text(L10n.scanTapChange).font(.footnote).foregroundStyle(.secondaryText)
                }
            }
            VStack(spacing: 0) {
                ForEach(Array(store.items.enumerated()), id: \.offset) { index, item in
                    line(item, at: index, assignable: assignable)
                    if index < store.items.count - 1 { Divider() }
                }
            }
            .background(PlacePalette.paper, in: .rect(cornerRadius: 22, style: .continuous))
            if !assignable, !store.hasAssignedItems {
                ScanNote(text: L10n.scanLinesOff)
            }
        }
    }

    private func line(_ item: ExpenseItem, at index: Int, assignable: Bool) -> some View {
        let mine = store.currentUserID.map { item.assignedTo == [$0] } ?? false
        // A line already taken can always be given back, even once the lines
        // stop fitting the total.
        let canTap = assignable || !item.assignedTo.isEmpty
        return Button {
            guard let me = store.currentUserID else { return }
            taps += 1
            store.send(.itemToggled(index, me), animation: Motion.spring)
        } label: {
            HStack(spacing: 10) {
                Text(item.name).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                if canTap {
                    Text(mine ? L10n.scanJustMe : L10n.scanShared)
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background((mine ? PaperTone.rose : PaperTone.mint).fill, in: .capsule)
                        .contentTransition(.opacity)
                }
                Text(Money.text(item.amount, currency: store.currency))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.pressableQuiet)
        .disabled(!canTap)
    }

    private func tiles(me: UserID) -> some View {
        let mine = store.state.share(of: me)
        let others = store.amountMinor - mine
        return HStack(alignment: .top, spacing: 10) {
            ScanTile(tone: .mint, title: L10n.scanYourShare, amount: mine, currency: store.currency)
            if store.paidBy == me {
                ScanTile(tone: .sky, title: L10n.scanOthersOwe, amount: others, currency: store.currency)
            }
        }
    }

    private var tick: some View {
        ScanCard {
            Toggle(isOn: Binding(
                get: { scan.ticksList },
                set: { scan.send(.binding(.set(\.ticksList, $0))) }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.scanTick(scan.state.bought.count)).font(.subheadline.weight(.semibold))
                    Text(scan.state.bought.map(\.name).formatted(.list(type: .and)))
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
            }
        }
    }
}

// MARK: - Bill

private struct ScanBillReview: View {
    let scan: StoreOf<ScanFeature>
    @Bindable var store: StoreOf<BillComposerFeature>
    let showMore: () -> Void

    var body: some View {
        ScanHeadline(
            picture: scan.picture, read: scan.draft, nameLabel: L10n.scanFromWho,
            title: $store.title, amount: $store.amountText, currency: store.currency
        ) {
            DatePicker(selection: $store.dueDate, displayedComponents: .date) {
                Text(L10n.scanDue).font(.subheadline.weight(.semibold))
            }
            if scan.draft != nil, scan.draft?.dueDate == nil {
                ScanNote(text: L10n.scanDueUnread)
            }
        }

        ScanCard {
            Toggle(isOn: Binding(
                get: { store.cycle == .monthly },
                set: { store.send(.binding(.set(\.cycle, $0 ? .monthly : .once))) }
            )) {
                Text(L10n.scanMonthly).font(.subheadline.weight(.semibold))
            }
        }

        if let error = store.inlineError {
            ScanNote(text: error, isError: true)
        }

        Button(action: showMore) {
            Text(L10n.scanMore)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .foregroundStyle(.accentText)
    }
}

// MARK: - Pieces

private struct ScanHeadline<Extra: View>: View {
    let picture: Data?
    let read: ScanDraft?
    let nameLabel: LocalizedStringResource
    @Binding var title: String
    @Binding var amount: String
    let currency: String
    @ViewBuilder let extra: Extra

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Text(read == nil ? L10n.scanYouType : L10n.scanWeRead)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                if let picture {
                    ScanPicture(data: picture)
                        .frame(width: 48, height: 62)
                        .clipShape(.rect(cornerRadius: 8, style: .continuous))
                        .rotationEffect(.degrees(4))
                }
            }
            TextField(text: $title) { Text(nameLabel) }
                .displayFont(.title2)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(ScanPaper.field, in: .rect(cornerRadius: 14, style: .continuous))
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                TextField(text: $amount) { Text(verbatim: "0") }
                    .keyboardType(.decimalPad)
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .accessibilityLabel(Text(L10n.scanTotal))
                Text(currency).font(.headline)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(ScanPaper.field, in: .rect(cornerRadius: 14, style: .continuous))
            if let read, read.total == nil, read.merchant == nil {
                Text(L10n.scanUnread).font(.footnote.weight(.medium))
            }
            extra
        }
        .foregroundStyle(ScanPaper.onHoney)
        .tint(ScanPaper.onHoney)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ScanPaper.honey, in: .rect(cornerRadius: 28, style: .continuous))
    }
}

private struct ScanCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 8) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlacePalette.paper, in: .rect(cornerRadius: 22, style: .continuous))
    }
}

private struct ScanTile: View {
    let tone: PaperTone
    let title: LocalizedStringResource
    let amount: Int
    let currency: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.footnote.weight(.semibold))
            MoneyText(amount, currency: currency)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tone.fill, in: .rect(cornerRadius: 22, style: .continuous))
        .animation(Motion.settle, value: amount)
        .accessibilityElement(children: .combine)
    }
}

private struct ScanNote: View {
    let text: String
    var isError = false

    init(text: LocalizedStringResource) {
        self.text = String(localized: text)
    }

    init(text: String, isError: Bool) {
        self.text = text
        self.isError = isError
    }

    var body: some View {
        Label { Text(text) } icon: {
            Image(systemName: isError ? "exclamationmark.circle.fill" : "eye")
        }
        .font(.footnote.weight(.medium))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
