import ComposableArchitecture
import PhotosUI
import SwiftUI

/// One expense, pushed on the stack that asked for it (`ExpensePageFeature`).
struct ExpensePageView: View {
    @Bindable var store: StoreOf<ExpensePageFeature>

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picked: [PhotosPickerItem] = []
    @FocusState private var commentFocused: Bool

    var body: some View {
        Group {
            if let detail = store.detail {
                content(detail)
            } else if store.isGone {
                EmptyStateView(
                    title: L10n.mpGoneTitle,
                    message: L10n.mpGoneMessage,
                    symbol: "receipt"
                )
                .frame(maxHeight: .infinity)
            } else {
                LoadingView()
            }
        }
        .background(Backdrop(tint: theme.accent))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if store.detail != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { store.send(.editTapped) } label: {
                            Label { Text(L10n.commonEdit) } icon: { Image(systemName: "pencil") }
                        }
                        Button(role: .destructive) { store.send(.deleteTapped) } label: {
                            Label { Text(L10n.commonDelete) } icon: { Image(systemName: "trash") }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel(Text(L10n.mpMore))
                }
            }
        }
        .task { await store.send(.task).finish() }
        .alert($store.scope(state: \.alert, action: \.alert))
        .hostedSheet(item: $store.scope(state: \.compose, action: \.compose)) { store in
            ExpenseComposerSheet(store: store)
        }
        .hostedSheet(item: $store.scope(state: \.report, action: \.report)) { store in
            ReportSheet(store: store)
        }
        .fullScreenCover(isPresented: $store.viewingReceipt.isPresent()) {
            ReceiptViewer(
                photos: store.receipts,
                index: store.viewingReceipt ?? 0,
                me: store.currentUserID,
                canRemove: { store.state.canRemove($0) },
                onReport: { store.send(.reportReceiptTapped($0)) },
                onRemove: { store.send(.removeReceiptTapped($0)) }
            )
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task {
                var photos: [IssuePhotoUpload] = []
                for item in items {
                    guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
                    // Decoding and squeezing a twelve-megapixel photo is not
                    // main-thread work.
                    let encoded = await Task.detached(priority: .userInitiated) {
                        ReceiptPhotoEncoding.encode(data)
                    }.value
                    if let encoded { photos.append(encoded) }
                }
                store.send(.receiptsPicked(photos))
            }
        }
    }

    // MARK: - Content

    private func content(_ detail: ExpenseDetail) -> some View {
        let expense = detail.expense
        return ScrollView {
            VStack(spacing: Metrics.stackSpacing) {
                hero(expense).appear(0)
                paidCard(detail).appear(1)
                splitCard(expense).appear(2)
                if !expense.items.isEmpty { linesCard(expense).appear(3) }
                receiptsCard.appear(3)
                if !detail.tripItems.isEmpty { tripCard(detail.tripItems).appear(4) }
                repeatCard(detail).appear(4)
                if expense.eventID != nil || expense.issueID != nil { linksCard(expense).appear(5) }
                commentsCard.appear(6)
            }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.bottom, Metrics.stackSpacing)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { commentBar }
    }

    private func hero(_ expense: Expense) -> some View {
        VStack(spacing: 10) {
            Image(systemName: expense.category.symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(expense.category.tint)
                .frame(width: 52, height: 52)
                .background(expense.category.tint.opacity(0.16), in: .circle)
                .accessibilityHidden(true)
            Text(expense.title)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            Text(Money.text(expense.amount, currency: expense.currency))
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(expense.spentAt.date, format: .dateTime.weekday(.wide).day().month(.wide).year())
                .font(.subheadline)
                .foregroundStyle(.secondaryText)
            if let note = expense.note, !note.isEmpty {
                Text(note)
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
                    .multilineTextAlignment(.center)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private func personRow(_ id: UserID, trailing: String, caption: String? = nil) -> some View {
        HStack(spacing: 12) {
            Avatar(
                initials: store.members[id: id]?.initials ?? "?",
                seed: id.rawValue, size: 32
            )
            Text(store.state.name(for: id))
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 0) {
                Text(trailing)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                if let caption {
                    Text(caption).font(.caption).foregroundStyle(.secondaryText)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func paidCard(_ detail: ExpenseDetail) -> some View {
        let expense = detail.expense
        let payers = detail.payers.isEmpty
            ? [ExpensePayer(userID: expense.paidBy, amount: expense.amount)] : detail.payers
        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(L10n.mpPaidBy, symbol: "creditcard")
                ForEach(payers) { payer in
                    personRow(payer.userID, trailing: Money.text(payer.amount, currency: expense.currency))
                }
            }
        }
    }

    private func splitCard(_ expense: Expense) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(L10n.mpSplit, subtitle: splitSubtitle(expense), symbol: "person.2")
                ForEach(expense.splits.filter { $0.amount != 0 }) { split in
                    personRow(split.userID, trailing: Money.text(split.amount, currency: expense.currency))
                }
            }
        }
    }

    private func splitSubtitle(_ expense: Expense) -> LocalizedStringResource {
        if !expense.items.isEmpty { return L10n.mpSplitByLines }
        switch expense.splitMode {
        case .equal: return L10n.financeSplitEqual
        case .shares: return L10n.financeSplitShares
        case .exact: return L10n.financeSplitExact
        }
    }

    private func linesCard(_ expense: Expense) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(L10n.mpLines, symbol: "list.bullet.rectangle")
                ForEach(Array(expense.items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.name.isEmpty ? String(localized: L10n.mpLineUnnamed) : item.name)
                                .font(.subheadline)
                            if item.assignedTo.isEmpty {
                                Text(L10n.mpSharedByAll).font(.caption).foregroundStyle(.secondaryText)
                            } else {
                                HStack(spacing: -6) {
                                    ForEach(item.assignedTo, id: \.self) { id in
                                        Avatar(initials: store.members[id: id]?.initials ?? "?", seed: id.rawValue, size: 20, viewable: false)
                                    }
                                }
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(Text(item.assignedTo.map { store.state.name(for: $0) }.formatted()))
                            }
                        }
                        Spacer(minLength: 8)
                        Text(Money.text(item.amount, currency: expense.currency))
                            .font(.system(.subheadline, design: .rounded, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(item.amount < 0 ? Palette.successText : Color.primary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    // MARK: Receipts

    private var receiptsCard: some View {
        let photos = store.receipts
        let room = 4 - photos.count - store.uploadingReceipts
        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(L10n.mpReceipts, symbol: "receipt")
                // Photos first, then the documents (a PDF receipt, an invoice),
                // then the two ways to add: one strip, so a receipt's pictures
                // and its papers read as one row.
                MoneyFilesStrip(
                    store: store.scope(state: \.documents, action: \.documents),
                    sources: [.files]
                ) {
                    ForEach(Array(photos.enumerated()), id: \.element.id) { position, photo in
                        Button { store.send(.binding(.set(\.viewingReceipt, position))) } label: {
                            RemoteImage(
                                url: photo.thumbURL.flatMap(URL.init(string:)),
                                targetSize: CGSize(width: 84, height: 112),
                                persistence: .disk
                            )
                            .frame(width: 84, height: 112)
                            .clipShape(.rect(cornerRadius: 12, style: .continuous))
                            .contentShape(.rect(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.pressable)
                        .accessibilityLabel(Text(L10n.mpReceiptOf(position + 1, photos.count)))
                    }
                    ForEach(0..<store.uploadingReceipts, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.secondary.opacity(0.15))
                            .frame(width: 84, height: 112)
                            .overlay { ProgressView().controlSize(.small) }
                            .accessibilityHidden(true)
                    }
                } trailing: {
                    if room > 0 {
                        PhotosPicker(selection: $picked, maxSelectionCount: room, matching: .images) {
                            VStack(spacing: 6) {
                                Image(systemName: "photo.badge.plus").font(.title3.weight(.semibold))
                                Text(L10n.mfAddPhoto).font(.caption.weight(.medium)).lineLimit(1)
                            }
                            .foregroundStyle(.accentText)
                            .frame(width: 84, height: 112)
                            .background(.quaternary, in: .rect(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.pressable)
                    }
                }
                .animation(reduceMotion ? nil : Motion.spring, value: photos.map(\.id))
            }
        }
    }

    // MARK: Shopping, repeating, links

    private func tripRow(_ item: TripItem) -> some View {
        let bought = item.isPurchased == true
        let gone = item.name == nil
        return Label {
            Text(item.name ?? String(localized: L10n.mpTripGone))
                .font(.subheadline)
                .foregroundStyle(gone ? HierarchicalShapeStyle.secondary : HierarchicalShapeStyle.primary)
        } icon: {
            Image(systemName: bought ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(bought ? Palette.successText : Color.secondary)
        }
    }

    private func tripCard(_ items: [TripItem]) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(L10n.mpTrip, symbol: "cart")
                ForEach(items) { item in
                    tripRow(item)
                }
            }
        }
    }

    private func repeatCard(_ detail: ExpenseDetail) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionHeader(L10n.mpRepeat, symbol: "arrow.triangle.2.circlepath")
                    PlusMark(isLocked: !store.isPlus)
                }
                if let rule = detail.recurrence {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rule.cycle.title).font(.subheadline.weight(.medium))
                            Text(rule.active
                                ? L10n.mpNextOn(rule.nextAt.date.formatted(.dateTime.day().month(.abbreviated)))
                                : L10n.mpPaused)
                                .font(.caption).foregroundStyle(.secondaryText)
                        }
                        Spacer()
                        Menu {
                            if rule.active {
                                Button(String(localized: L10n.mpPause), systemImage: "pause") {
                                    store.send(.pauseRepeatTapped(rule.id))
                                }
                            } else {
                                Button(String(localized: L10n.mpResume), systemImage: "play") {
                                    store.send(.resumeRepeatTapped(rule.id))
                                }
                            }
                            Button(String(localized: L10n.mpStopRepeating), systemImage: "xmark", role: .destructive) {
                                store.send(.stopRepeatTapped(rule.id))
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle").font(.title3)
                                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                        }
                        .accessibilityLabel(Text(L10n.mpMore))
                    }
                } else {
                    Menu {
                        ForEach(RecurrenceCycle.allCases) { cycle in
                            Button(String(localized: cycle.title)) { store.send(.repeatChosen(cycle)) }
                        }
                    } label: {
                        Label { Text(L10n.mpMakeRepeat) } icon: { Image(systemName: "repeat") }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.accentText)
                    }
                }
            }
        }
    }

    private func linksCard(_ expense: Expense) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 4) {
                if let id = expense.eventID {
                    linkRow(
                        symbol: "calendar", tint: Palette.indigo,
                        title: expense.eventTitle ?? String(localized: L10n.mpEventLink)
                    ) { store.send(.eventTapped(id)) }
                }
                if let id = expense.issueID {
                    linkRow(
                        symbol: "wrench.adjustable.fill", tint: Palette.statIssues,
                        title: expense.issueTitle ?? String(localized: L10n.mpIssueLink)
                    ) { store.send(.issueTapped(id)) }
                }
            }
        }
    }

    private func linkRow(symbol: String, tint: Color, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(tint).frame(width: 24)
                Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.primary).lineLimit(1)
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiaryText)
            }
            .frame(minHeight: Metrics.minTapTarget)
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
    }

    // MARK: Comments

    private var commentsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(L10n.mpComments, symbol: "bubble.left.and.bubble.right")
                let rows = store.visibleComments
                if rows.isEmpty && store.pending.isEmpty {
                    Text(L10n.mpNoComments).font(.subheadline).foregroundStyle(.secondaryText)
                }
                ForEach(rows) { comment in commentRow(comment) }
                ForEach(store.pending) { pending in
                    commentBody(
                        author: store.currentUserID, name: store.state.name(for: store.currentUserID),
                        text: pending.body, time: nil
                    )
                    .opacity(0.55)
                }
            }
            .animation(reduceMotion ? nil : Motion.spring, value: store.visibleComments.map(\.id))
        }
    }

    private func commentRow(_ comment: ExpenseComment) -> some View {
        let mine = comment.authorID == store.currentUserID
        return commentBody(
            author: comment.authorID, name: store.state.name(for: comment.authorID),
            text: comment.body, time: comment.created?.date
        )
        .contextMenu {
            if mine {
                Button { store.send(.editCommentTapped(comment.id)); commentFocused = true } label: {
                    Label { Text(L10n.commonEdit) } icon: { Image(systemName: "pencil") }
                }
                Button(role: .destructive) { store.send(.removeCommentTapped(comment.id)) } label: {
                    Label { Text(L10n.commonDelete) } icon: { Image(systemName: "trash") }
                }
            } else {
                Button { store.send(.reportCommentTapped(comment.id)) } label: {
                    Label { Text(L10n.reportTitle) } icon: { Image(systemName: "flag") }
                }
            }
        }
    }

    private func commentBody(author: UserID?, name: String, text: String, time: Date?) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Avatar(
                initials: author.flatMap { store.members[id: $0]?.initials } ?? "?",
                seed: author?.rawValue ?? "", size: 30
            )
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name).font(.footnote.weight(.semibold))
                    if let time {
                        RelativeTime.text(for: time).font(.caption).foregroundStyle(.secondaryText)
                    }
                }
                Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var commentBar: some View {
        VStack(spacing: 4) {
            if store.editingComment != nil {
                HStack {
                    Label { Text(L10n.mpEditingComment) } icon: { Image(systemName: "pencil") }
                        .font(.caption.weight(.medium)).foregroundStyle(.secondaryText)
                    Spacer()
                    Button(String(localized: L10n.commonCancel)) {
                        store.send(.binding(.set(\.editingComment, nil)))
                        store.send(.binding(.set(\.draft, "")))
                    }
                    .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 20)
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField(String(localized: L10n.mpCommentPlaceholder), text: $store.draft, axis: .vertical)
                    .lineLimit(1...4)
                    .onChange(of: store.draft) { _, text in
                        if text.count > ExpensePageFeature.commentLimit {
                            store.draft = String(text.prefix(ExpensePageFeature.commentLimit))
                        }
                    }
                    .focused($commentFocused)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .glassEffect(.regular, in: .rect(cornerRadius: 20, style: .continuous))
                Button { store.send(.sendTapped) } label: {
                    Image(systemName: "arrow.up")
                        .font(.body.weight(.bold))
                        .foregroundStyle(.onAccent)
                        .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                }
                .buttonStyle(.glassProminent)
                .tint(theme.accentFill)
                .buttonBorderShape(.circle)
                .disabled(!store.canSend)
                .accessibilityLabel(Text(L10n.mpSend))
            }
            .padding(.horizontal, 12)
        }
        .padding(.vertical, 8)
    }
}

extension RecurrenceCycle {
    var title: LocalizedStringResource {
        switch self {
        case .weekly: L10n.mpEveryWeek
        case .monthly: L10n.mpEveryMonth
        case .yearly: L10n.mpEveryYear
        }
    }
}
