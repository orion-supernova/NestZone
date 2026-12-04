import ComposableArchitecture
import PhotosUI
import SwiftUI

/// One house problem, and everything the household has done about it.
///
/// Read top to bottom it is a story: here is the thing, here is how bad it is,
/// here is how far along it has got, here is what has been arranged about it,
/// and here is what everybody has said. The plan card in the middle is the part
/// that makes this more than a note — four buttons that each write a real row in
/// another module rather than a private copy of one.
public struct IssueDetailView: View {
    @Bindable var store: StoreOf<IssueDetailFeature>

    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.locale) private var locale
    /// Problems are Plus: a house without it can read one and delete it, and
    /// nothing else on this screen writes.
    @Shared(.pro) private var pro
    @Namespace private var glass
    private let moderation = ModerationDirectory.shared

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picked: [PhotosPickerItem] = []
    /// Pictures for the note being written, and the two pickers the bar's
    /// menu opens (the problem's own pictures, or this note's).
    @State private var notePicked: [PhotosPickerItem] = []
    @State private var showsNotePicker = false
    @State private var showsProblemPicker = false
    @State private var viewing: CommentPhotoViewing?
    /// A report asked for from the full-screen viewer, sent once it has gone:
    /// a sheet presented in the same moment as a cover leaving is dropped.
    @State private var pendingReport: (IssueEntryID, String)?
    @FocusState private var isComposing: Bool

    public init(store: StoreOf<IssueDetailFeature>) {
        self.store = store
    }

    private var issue: HouseIssue { store.current }

    public var body: some View {
        ScrollView {
            LazyVStack(spacing: Metrics.sectionSpacing) {
                // Photos this person reported are not drawn for them again.
                let photos = issue.photos.filter { !moderation.isPhotoHidden($0.id) }
                if !photos.isEmpty {
                    IssuePhotoStrip(
                        photos: photos,
                        onDelete: { storageID in store.send(.removePhotoTapped(storageID)) },
                        onReport: { storageID in store.send(.reportPhotoTapped(storageID)) }
                    )
                    .padding(.horizontal, Metrics.screenPadding)
                    .appear(0)
                }

                headline.appear(1)
                statusCard.appear(2)

                if store.awaitsVerdict, pro.isPro {
                    verdictPrompt.appear(3)
                }

                planCard.appear(4)

                if let asset = store.detail?.asset {
                    assetCard(asset).appear(5)
                }
                if let contact = store.detail?.contact?.asContact {
                    contactCard(contact).appear(5)
                } else if issue.vendorName != nil || issue.vendorPhone != nil {
                    vendorCard.appear(5)
                }
                if !store.previously.isEmpty {
                    previouslyCard.appear(6)
                }

                timelineCard.appear(7)
            }
            .padding(.bottom, Metrics.scrollBottomInset)
        }
        .background(Backdrop(tint: theme.accent))
        .scrollDismissesKeyboard(.interactively)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle(Text(issue.title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { overflowMenu }
        }
        .safeAreaInset(edge: .bottom) { if pro.isPro { composer } }
        // The problem is fixed. The one thing on this screen worth celebrating.
        .overlay { ConfettiBurst(trigger: store.fixedCelebration) }
        // Bumped only when this person's own move lands on Fixed (see
        // `commitStatus`), never by a push — so the haptic is theirs too.
        .sensoryFeedback(.success, trigger: store.fixedCelebration)
        .task { await store.send(.task).finish() }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            // Cleared immediately so the picker is ready for the next set and a
            // re-render cannot re-send the same images.
            picked = []
            Task {
                var loaded: [Data] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        loaded.append(data)
                    }
                }
                store.send(.photosPicked(loaded))
            }
        }
        .onChange(of: notePicked) { _, items in
            guard !items.isEmpty else { return }
            notePicked = []
            Task {
                var loaded: [Data] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        loaded.append(data)
                    }
                }
                store.send(.commentPhotosPicked(loaded))
            }
        }
        .photosPicker(
            isPresented: $showsNotePicker,
            selection: $notePicked,
            maxSelectionCount: max(1, store.commentPhotoRoom),
            matching: .images
        )
        .photosPicker(
            isPresented: $showsProblemPicker,
            selection: $picked,
            maxSelectionCount: 4,
            matching: .images
        )
        .fullScreenCover(item: $viewing, onDismiss: {
            guard let (entryID, storageID) = pendingReport else { return }
            pendingReport = nil
            store.send(.reportCommentPhotoTapped(entryID, storageID))
        }) { item in
            CommentPhotoViewer(viewing: item) { entryID, storageID in
                pendingReport = (entryID, storageID)
            }
        }
        .alert($store.scope(state: \.alert, action: \.alert))
        .confirmationDialog($store.scope(state: \.confirm, action: \.confirm))
        // A sheet keeps its content alive for a moment after its item is
        // cleared, and its text field reads its binding on its own update,
        // before this body runs again. `Binding(_:)` on an optional only checks
        // once, when it is made — every read after that force-unwraps, so the
        // dismissal it was meant to survive is exactly where it crashed (1.9.1,
        // TestFlight). `holding(_:)` reads the last value instead of trapping.
        .hostedSheet(item: $store.statusNote) { presented in
            let note = $store.statusNote.holding(presented)
            StatusNoteSheet(
                note: note.wrappedValue,
                text: note.text,
                onConfirm: { store.send(.statusNoteConfirmed) },
                onCancel: { store.send(.statusNoteDismissed) }
            )
            .presentationDetents([.height(320)])
        }
        .hostedSheet(item: $store.partsDraft) { presented in
            let draft = $store.partsDraft.holding(presented)
            PartsSheet(
                text: draft.text,
                isReady: draft.wrappedValue.isReady,
                onConfirm: { store.send(.partsConfirmed) },
                onCancel: { store.send(.binding(.set(\.partsDraft, nil))) }
            )
            .presentationDetents([.medium, .large])
            .presentationContentInteraction(.scrolls)
        }
        .hostedSheet(item: $store.visitDraft) { presented in
            VisitSheet(
                draft: $store.visitDraft.holding(presented),
                contacts: store.contacts,
                onPickContact: { store.send(.visitContactTapped($0)) },
                onConfirm: { store.send(.visitConfirmed) },
                onCancel: { store.send(.binding(.set(\.visitDraft, nil))) }
            )
            .presentationDetents([.medium, .large])
            .presentationContentInteraction(.scrolls)
        }
        .hostedSheet(item: $store.scope(state: \.expense, action: \.expense)) { store in
            ExpenseComposerSheet(store: store)
        }
        .hostedSheet(item: $store.scope(state: \.report, action: \.report)) { store in
            ReportSheet(store: store)
        }
        .overlay(alignment: .bottom) {
            if let notice = store.notice {
                ReportNoticeToast(notice: notice)
                    .padding(.bottom, 12)
                    .transition(AnyTransition.move(edge: .bottom).combined(with: .opacity).reduced(reduceMotion))
            }
        }
        .animation(Motion.spring, value: store.notice)
        .hostedSheet(item: $store.scope(state: \.edit, action: \.edit)) { store in
            IssueComposerSheet(store: store)
        }
    }

    // MARK: - Headline

    /// "today", "yesterday", "3 days ago" in the person's language; a bare
    /// "0d ago" read as a broken counter on something reported this morning.
    private func reportedAgo(days: Int) -> String {
        // Days and up only, so the same day reads "today", never "now".
        let style = Date.RelativeFormatStyle(
            allowedFields: [.year, .month, .week, .day],
            presentation: .named, unitsStyle: .wide, locale: locale
        )
        let date = Calendar.current.date(byAdding: .day, value: -max(days, 0), to: .now) ?? .now
        return style.format(date)
    }

    private var headline: some View {
        GlassCard(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: issue.category.symbol)
                        .font(.title3)
                        .foregroundStyle(issue.severity.tint)
                        .frame(width: 44, height: 44)
                        .background(issue.severity.tint.opacity(0.16), in: .circle)
                        .pulse(issue.severity.demandsAttention && issue.isOpen)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(issue.title)
                            .font(.title3.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        Text(L10n.issuesReportedBy(
                            store.state.name(for: issue.reportedBy),
                            reportedAgo(days: issue.ageDays)
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                    }
                }

                if let details = issue.details, !details.isEmpty {
                    Text(details)
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                FlowLayout(spacing: 6, lineSpacing: 6) {
                    Badge(
                        String(localized: issue.severity.title),
                        tint: issue.severity.tint,
                        symbol: issue.severity.symbol
                    )
                    Badge(String(localized: issue.area.title), tint: Palette.textSecondary, symbol: issue.area.symbol)
                    Badge(
                        String(localized: issue.category.title),
                        tint: Palette.textSecondary,
                        symbol: issue.category.symbol
                    )
                    if issue.isUnderWarranty, let until = issue.warrantyUntil {
                        // The single most valuable fact on this screen when it
                        // is true: a broken appliance under warranty is a phone
                        // call, and one a fortnight out of it is a bill.
                        Badge(
                            String(localized: L10n.issuesWarrantyUntil(
                                until.date.formatted(.dateTime.day().month(.abbreviated).year())
                            )),
                            tint: Palette.success,
                            symbol: "checkmark.shield.fill"
                        )
                    }
                    if let due = issue.dueBy {
                        Badge(
                            String(localized: issue.isOverdue
                                ? L10n.issuesOverdueBy(-(issue.daysUntilDue() ?? 0))
                                : L10n.issuesDueOn(
                                    due.date.formatted(.dateTime.day().month(.abbreviated))
                                )),
                            tint: issue.isOverdue ? Palette.danger : Palette.warning,
                            symbol: "calendar.badge.exclamationmark"
                        )
                    }
                }

                if pro.isPro {
                    Divider().opacity(0.4)

                    HStack(spacing: 10) {
                        MeTooButton(count: issue.affectedCount, isOn: store.isAffected) {
                            store.send(.meTooTapped)
                        }
                        Spacer(minLength: 4)
                        assigneeMenu
                    }
                }
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
        .animation(Motion.spring, value: issue)
    }

    /// Whose job it is.
    ///
    /// A menu on the avatar rather than a row in a form: the question is asked
    /// far more often than the rest of the report is edited, and burying it in
    /// the composer is how a household ends up with nine problems and nobody's
    /// name on any of them.
    private var assigneeMenu: some View {
        Menu {
            ForEach(store.assigneeOptions) { member in
                Button { store.send(.assignTapped(member.id)) } label: {
                    Label {
                        Text(member.id == store.currentUserID
                            ? String(localized: L10n.issuesYou)
                            : member.displayName)
                    } icon: {
                        Image(systemName: issue.assignedTo == member.id
                            ? "checkmark"
                            : "person")
                    }
                }
            }
            if issue.assignedTo != nil {
                Divider()
                Button(role: .destructive) { store.send(.assignTapped(nil)) } label: {
                    Label { Text(L10n.issuesUnassign) } icon: {
                        Image(systemName: "person.slash")
                    }
                }
            }
        } label: {
            HStack(spacing: 7) {
                if let assignee = store.state.member(issue.assignedTo) {
                    // This is a `Menu`'s label. A tap has to open the
                    // menu, or the only way to reassign a problem is gone.
                    Avatar(
                        initials: assignee.initials,
                        seed: assignee.id.rawValue,
                        size: 24,
                        viewable: false
                    )
                    Text(store.state.name(for: issue.assignedTo))
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                } else {
                    Image(systemName: "person.crop.circle.badge.plus")
                        .font(.caption)
                    Text(L10n.issuesAssign)
                        .font(.caption.weight(.medium))
                }
            }
            .foregroundStyle(issue.assignedTo == nil ? Palette.textSecondary : Color.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .glassEffect(.regular.interactive(), in: .capsule)
            .contentShape(.capsule)
        }
        .accessibilityLabel(Text(L10n.issuesAssign))
    }

    // MARK: - Status

    private var statusCard: some View {
        GlassCard(padding: 18) {
            VStack(spacing: 16) {
                StatusTrack(status: issue.status) { store.send(.statusTapped($0)) }
                    .allowsHitTesting(pro.isPro)

                if issue.status == .blocked,
                   let reason = issue.blockedReason, !reason.isEmpty {
                    Label { Text(reason) } icon: {
                        Image(systemName: "hand.raised.fill")
                    }
                    .font(.footnote)
                    .foregroundStyle(Palette.warningText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
                }

                if issue.status == .fixed,
                   let resolution = issue.resolution, !resolution.isEmpty {
                    Label { Text(resolution) } icon: {
                        // What fixed it arrives with a small pop of the seal.
                        Image(systemName: "checkmark.seal.fill")
                            .bounces()
                    }
                    .font(.footnote)
                    .foregroundStyle(Palette.successText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
                }

                if issue.status.isOpen, let resolution = issue.resolution, !resolution.isEmpty {
                    lastTime(resolution)
                        .transition(.opacity)
                }

                if pro.isPro, let next = issue.status.next {
                    PrimaryButton(issue.status.advanceTitle, symbol: next.symbol) {
                        store.send(.statusTapped(next))
                    }
                }
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
        .animation(Motion.spring, value: issue.status)
    }

    /// The chore has been done, but nobody has said whether it worked.
    ///
    /// This is the whole reason finishing a chore does not close the problem on
    /// its own: "call the plumber" is a chore somebody can finish while the tap
    /// goes on dripping. The app says what it knows and asks; it does not
    /// decide.
    private var verdictPrompt: some View {
        GlassCard(padding: 16, tint: Palette.success.opacity(0.14)) {
            VStack(alignment: .leading, spacing: 12) {
                Label {
                    Text(L10n.issuesVerdictTitle)
                        .font(.subheadline.weight(.semibold))
                } icon: {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Palette.success)
                }
                Text(L10n.issuesVerdictMessage)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button { store.send(.statusTapped(.fixed)) } label: {
                        Text(L10n.issuesVerdictFixed)
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Palette.answerYes)

                    Button { store.send(.statusTapped(.inProgress)) } label: {
                        Text(L10n.issuesVerdictNotYet)
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.glass)
                }
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
        .transition(.opacity.combined(with: .offset(y: -6)))
    }

    // MARK: - The plan

    /// The four things a household actually does about a broken thing.
    ///
    /// Each one writes a real row in the module that owns it: a chore on the
    /// task list, a visit in the calendar, parts on the shopping list, a receipt
    /// in the ledger. Nothing here is a private copy — which is why the tiles
    /// can show live state (finished, bought, spent) without this screen
    /// subscribing to four more queries.
    private var planCard: some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(
                L10n.issuesPlanTitle,
                subtitle: store.hasPlan ? nil : L10n.issuesPlanSubtitle,
                symbol: "list.bullet.clipboard"
            )

            GlassList {
                choreRow
                visitRow
                partsRow
                costRow
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
        .animation(Motion.spring, value: store.detail)
    }

    private var choreRow: some View {
        PlanRow(
            symbol: "checklist",
            tint: Palette.statTasks,
            title: L10n.issuesPlanChore,
            detail: store.detail?.task.map { task in
                task.isCompleted
                    ? Text(L10n.issuesChoreDone)
                    : Text(store.state.name(for: task.assignedTo))
            },
            state: store.detail?.task.map { $0.isCompleted ? .done : .active } ?? .empty,
            actionTitle: L10n.issuesPlanMakeChore,
            glass: glass
        ) {
            store.send(.makeChoreTapped)
        }
    }

    private var visitRow: some View {
        // A visit still ahead of the household is moved, not duplicated — so
        // the control says "move it" rather than offering a second appointment
        // nobody would find their way back to cancel.
        let upcoming = store.detail?.event.map { !$0.hasHappened } ?? false
        return PlanRow(
            symbol: "calendar.badge.clock",
            tint: Palette.statEvents,
            title: L10n.issuesPlanVisit,
            detail: store.detail?.event.map { event in
                Text(event.startsAt.date, format: .startOfLine(.dateTime.weekday(.abbreviated).day()
                    .month(.abbreviated).hour().minute()))
            },
            state: store.detail?.event.map { $0.hasHappened ? .done : .active } ?? .empty,
            actionTitle: upcoming ? L10n.issuesPlanMoveVisit : L10n.issuesPlanBookVisit,
            actionSymbol: upcoming ? "calendar.badge.clock" : nil,
            glass: glass,
            onOpen: store.detail?.event != nil ? { store.send(.openEventTapped) } : nil
        ) {
            store.send(.scheduleVisitTapped)
        }
    }

    private var partsRow: some View {
        let total = store.detail?.partsTotal ?? 0
        let bought = store.detail?.partsPurchased ?? 0
        return PlanRow(
            symbol: "cart.fill",
            tint: Palette.statShopping,
            title: L10n.issuesPlanParts,
            detail: total > 0 ? Text(L10n.issuesPartsProgress(bought, total)) : nil,
            state: total == 0 ? .empty : (bought == total ? .done : .active),
            actionTitle: L10n.issuesPlanAddParts,
            progress: store.detail?.partsProgress,
            glass: glass,
            onOpen: total > 0 ? { store.send(.openShoppingListTapped) } : nil
        ) {
            store.send(.addPartsTapped)
        }
    }

    private var costRow: some View {
        let estimate = issue.costEstimate
        return PlanRow(
            symbol: "creditcard.fill",
            tint: Palette.indigo,
            title: L10n.issuesPlanCost,
            detail: store.spent > 0
                ? Text(estimate.map { limit in
                    String(localized: L10n.issuesCostOfEstimate(
                        Money.text(store.spent, currency: store.currency),
                        Money.compactText(limit, currency: store.currency)
                    ))
                } ?? Money.text(store.spent, currency: store.currency))
                : estimate.map { limit in
                    Text(L10n.issuesEstimateOnly(
                        Money.text(limit, currency: store.currency)
                    ))
                },
            state: store.spent > 0 ? .active : .empty,
            actionTitle: L10n.issuesPlanLogCost,
            progress: store.detail?.estimateProgress,
            isOver: store.detail?.isOverEstimate ?? false,
            glass: glass
        ) {
            store.send(.logCostTapped)
        }
    }

    // MARK: - Who to call

    private var vendorCard: some View {
        GlassCard(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(L10n.issuesVendorTitle, symbol: "person.badge.shield.checkmark")

                if let name = issue.vendorName, !name.isEmpty {
                    Text(name)
                        .font(.subheadline.weight(.medium))
                }

                HStack(spacing: 10) {
                    if let call = store.state.callURL {
                        Button { openURL(call) } label: {
                            Label {
                                Text(issue.vendorPhone ?? "")
                            } icon: {
                                Image(systemName: "phone.fill")
                            }
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(Palette.answerYes)
                    }
                    if let web = store.state.vendorWebURL {
                        Button { openURL(web) } label: {
                            Label { Text(L10n.issuesVendorWebsite) } icon: {
                                Image(systemName: "safari")
                            }
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.glass)
                    }
                }
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
    }

    // MARK: - The appliance and the contact it names

    private func assetCard(_ asset: IssueAssetLink) -> some View {
        Button { store.send(.openAssetTapped) } label: {
            GlassCard(padding: 16) {
                HStack(spacing: 12) {
                    Image(systemName: asset.kind.symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.accentText)
                        .frame(width: 38, height: 38)
                        .background(theme.accent.opacity(0.14), in: .circle)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(asset.name).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                        HStack(spacing: 6) {
                            Text(asset.kind.title).font(.caption).foregroundStyle(.secondaryText)
                            WarrantyChip(until: asset.warrantyUntil)
                        }
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Palette.accessory)
                }
            }
        }
        .buttonStyle(.pressable)
        .padding(.horizontal, Metrics.screenPadding)
    }

    private func contactCard(_ contact: HomeContact) -> some View {
        GlassCard(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(L10n.issuesVendorTitle, symbol: contact.role.symbol)
                HStack(spacing: 8) {
                    Text(contact.name).font(.subheadline.weight(.medium))
                    if contact.rating != nil { StarRating(rating: contact.rating) }
                }
                HStack(spacing: 10) {
                    reachButton(L10n.recReachCall, "phone.fill", contact.callURL, prominent: true)
                    reachButton(L10n.recReachMessage, "message.fill", contact.messageURL)
                    reachButton(L10n.recReachEmail, "envelope.fill", contact.mailURL)
                }
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
    }

    @ViewBuilder
    private func reachButton(
        _ title: LocalizedStringResource, _ symbol: String, _ url: URL?, prominent: Bool = false
    ) -> some View {
        if let url {
            Button { openURL(url) } label: {
                Label { Text(title) } icon: { Image(systemName: symbol) }
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 38)
                    .contentShape(.rect)
            }
            .buttonStyle(.glass)
        }
    }

    // MARK: - Last time

    /// What happened the last time this exact thing went.
    ///
    /// The resolution somebody wrote six months ago is the single most useful
    /// sentence on the screen, and it is the only reason the app asks for one.
    private var previouslyCard: some View {
        GlassCard(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(
                    L10n.issuesPreviouslyTitle,
                    subtitle: L10n.issuesPreviouslySubtitle,
                    symbol: "clock.arrow.circlepath"
                )

                VStack(spacing: 10) {
                    ForEach(store.previously) { entry in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Image(systemName: entry.status.symbol)
                                    .font(.caption2)
                                    .foregroundStyle(entry.status.tint)
                                Text(entry.title)
                                    .font(.footnote.weight(.medium))
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                if let at = entry.resolvedAt {
                                    Text(at.date, format: .dateTime.month(.abbreviated).year())
                                        .font(.caption)
                                        .foregroundStyle(.secondaryText)
                                }
                            }
                            if let resolution = entry.resolution, !resolution.isEmpty {
                                Text(resolution)
                                    .font(.caption)
                                    .foregroundStyle(.secondaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
    }

    /// What fixed it the time before, while it is broken again. Quiet on
    /// purpose: it is a memory aid for whoever picks the repair up, not news.
    private func lastTime(_ resolution: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label { Text(L10n.issueLastTime(resolution)) } icon: {
                Image(systemName: "clock.arrow.circlepath")
            }
            .font(.footnote)
            .foregroundStyle(.secondaryText)

            if let fix = store.lastFix {
                HStack(spacing: 4) {
                    Text(store.state.name(for: fix.authorID))
                    Text(verbatim: "·")
                    RelativeTimeText(fix.created)
                }
                .font(.caption)
                .foregroundStyle(.tertiaryText)
                // Lines up under the text, past the label's icon.
                .padding(.leading, 22)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Timeline

    private var timelineCard: some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(L10n.issuesTimelineTitle, symbol: "text.bubble") {
                if store.uploading > 0 {
                    HStack(spacing: 5) {
                        ProgressView().controlSize(.mini)
                        Text(L10n.issuesUploading(store.uploading))
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                }
            }

            if store.isLoading && store.timeline.isEmpty {
                SkeletonList(rows: 3, height: 48)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(store.timeline.enumerated()), id: \.element.id) { index, entry in
                        TimelineRow(
                            entry: entry,
                            authorName: entry.authorID.map { store.state.name(for: $0) },
                            author: store.state.member(entry.authorID),
                            isFirst: index == 0,
                            isLast: index == store.timeline.count - 1,
                            canRemove: pro.isPro && entry.isRemovable(by: store.currentUserID),
                            onOpenPhoto: { photos, position in
                                viewing = CommentPhotoViewing(
                                    entryID: entry.id,
                                    photos: photos,
                                    index: position,
                                    canReport: entry.authorID != store.currentUserID
                                )
                            }
                        ) {
                            store.send(.deleteEntryTapped(entry.id))
                        }
                    }
                }
                .animation(Motion.spring, value: store.timeline)
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
    }

    /// The bar at the bottom: say something, or add a picture.
    ///
    /// Pinned rather than at the end of the scroll, because on a problem with
    /// twenty entries the one thing you came to do would otherwise be twenty
    /// entries away.
    private var composer: some View {
        // Read out here, not inside the picker's label. That closure is
        // `@Sendable`, so reaching into the main-actor environment from within
        // it is a concurrency warning — and a value read once per render is
        // cheaper than one read per rebuild of the label anyway.
        let accent = theme.accent
        let room = store.commentPhotoRoom
        return VStack(spacing: 0) {
        if !store.commentPhotos.isEmpty || store.encoding > 0 {
            DraftPhotoRow(
                photos: store.commentPhotos,
                compressing: store.encoding
            ) { store.send(.removeDraftPhotoTapped($0)) }
            .padding(.horizontal, Metrics.screenPadding + 4)
            .padding(.bottom, 8)
        }
        HStack(spacing: 10) {
            Menu {
                Button { showsNotePicker = true } label: {
                    Label { Text(L10n.issueCommentPhotoAttach) } icon: {
                        Image(systemName: "text.bubble")
                    }
                }
                .disabled(room == 0)
                Button { showsProblemPicker = true } label: {
                    Label { Text(L10n.issueCommentPhotoToProblem) } icon: {
                        Image(systemName: "photo.badge.plus")
                    }
                }
            } label: {
                Image(systemName: "camera.fill")
                    .font(.body)
                    .foregroundStyle(accent)
                    .frame(width: 38, height: 38)
                    .contentShape(.circle)
            }
            .accessibilityLabel(Text(L10n.issuesAddPhoto))

            TextField(text: $store.draft, axis: .vertical) {
                Text(L10n.issuesCommentPlaceholder)
            }
            .font(.subheadline)
            .lineLimit(1...4)
            .focused($isComposing)
            .textInputAutocapitalization(.sentences)

            Button { store.send(.postTapped) } label: {
                Group {
                    if store.isPosting {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.up")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(theme.onAccent)
                    }
                }
                .frame(width: 32, height: 32)
                .background(store.canPost ? theme.accentFill : Color.secondary.opacity(0.35), in: .circle)
                .contentShape(.circle)
            }
            .buttonStyle(.pressable)
            .disabled(!store.canPost)
            .animation(Motion.spring, value: store.canPost)
            .accessibilityLabel(Text(L10n.issuesPostComment))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.horizontal, Metrics.screenPadding)
        .padding(.bottom, 8)
        }
    }

    // MARK: - Overflow

    private var overflowMenu: some View {
        Menu {
            if pro.isPro {
                Button { store.send(.editTapped) } label: {
                    Label { Text(L10n.commonEdit) } icon: { Image(systemName: "pencil") }
                }

                Section(String(localized: L10n.issuesMoveTo)) {
                    ForEach(store.otherStatuses) { status in
                        Button { store.send(.statusTapped(status)) } label: {
                            Label { Text(status.title) } icon: {
                                Image(systemName: status.symbol)
                            }
                        }
                    }
                }

                Divider()
            }
            if issue.isOpen {
                Button { store.send(.shareTapped) } label: {
                    Label { Text(L10n.recShareWithLandlord) } icon: { Image(systemName: "link") }
                }
            }
            Divider()
            Button(role: .destructive) { store.send(.deleteTapped) } label: {
                Label { Text(L10n.commonDelete) } icon: { Image(systemName: "trash") }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .tint(.primary)
        .accessibilityLabel(Text(L10n.commonMore))
    }
}

// MARK: - Plan rows

/// One line of the plan: what it is, what has been arranged, and the one button
/// that arranges it.
private struct PlanRow: View {
    enum PlanState {
        /// Nothing arranged yet — the row is an invitation.
        case empty
        /// Arranged and still running.
        case active
        /// Arranged and finished.
        case done
    }

    let symbol: String
    let tint: Color
    let title: LocalizedStringResource
    let detail: Text?
    let state: PlanState
    let actionTitle: LocalizedStringResource
    /// Overrides the `+` when the control does something other than add — a
    /// visit already booked is moved rather than duplicated, and a plus over
    /// that is a promise the server would not keep.
    var actionSymbol: String? = nil
    var progress: Double? = nil
    var isOver: Bool = false
    let glass: Namespace.ID
    /// Present when the arranged thing lives somewhere else worth going to.
    var onOpen: (() -> Void)? = nil
    let action: () -> Void
    /// Arranging anything is Plus; a house without it sees the plan, not the
    /// buttons.
    @Shared(.pro) private var pro

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(tint.opacity(state == .empty ? 0.1 : 0.18))
                    .frame(width: 36, height: 36)
                Image(systemName: state == .done ? "checkmark" : symbol)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(state == .empty ? Palette.accessory : tint)
                    .contentTransition(.symbolEffect(.replace))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(state == .empty ? Palette.textSecondary : .primary)
                if let detail {
                    detail
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                        .lineLimit(1)
                }
                if let progress, progress > 0 {
                    GeometryReader { geo in
                        Capsule()
                            .fill(isOver ? Palette.danger : tint)
                            .frame(width: max(3, geo.size.width * min(1, progress)))
                    }
                    .frame(height: 4)
                    .background(Capsule().fill(.quaternary))
                    .padding(.top, 1)
                }
            }

            Spacer(minLength: 4)

            if let onOpen {
                Button(action: onOpen) {
                    Image(systemName: "arrow.up.forward")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Palette.accessoryStrong)
                        .frame(width: 32, height: 32)
                        .contentShape(.circle)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(Text(L10n.commonOpen))
            }

            if pro.isPro {
                Button(action: action) {
                    Image(systemName: actionSymbol ?? (state == .empty ? "plus" : "plus.circle"))
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(tint)
                        .frame(width: 32, height: 32)
                        .contentShape(.circle)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(Text(actionTitle))
            }
        }
        .glassRow()
        .glassEffectID("plan-\(symbol)", in: glass)
        .animation(Motion.spring, value: state)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Timeline rows

/// One entry in the history, on a continuous rail.
///
/// The rail is what makes it read as a sequence rather than as a stack of cards:
/// a problem's history is one thing that happened after another, and losing that
/// is losing most of what the timeline is for.
private struct TimelineRow: View {
    let entry: IssueEntry
    let authorName: String?
    let author: User?
    let isFirst: Bool
    let isLast: Bool
    let canRemove: Bool
    /// The note's pictures, minus any this person reported, and which one was
    /// tapped.
    let onOpenPhoto: ([IssueCommentPhoto], Int) -> Void
    let onRemove: () -> Void

    private let moderation = ModerationDirectory.shared

    /// A picture this person reported is not drawn for them again.
    private var visiblePhotos: [IssueCommentPhoto] {
        entry.photos.filter { !moderation.isPhotoHidden($0.id) }
    }

    private var tint: Color {
        entry.toStatus?.tint ?? (entry.kind == .comment ? Palette.accessory : Palette.indigo)
    }

    private var symbol: String {
        switch entry.kind {
        case .comment: "text.bubble.fill"
        case .status: entry.toStatus?.symbol ?? "arrow.right.circle.fill"
        case .link: "link"
        case .system: "sparkles"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                // The rail runs behind every marker but stops at the ends, so
                // the first and last entries do not trail a line into nothing.
                Rectangle()
                    .fill(isFirst ? Color.clear : Color.secondary.opacity(0.22))
                    .frame(width: 2, height: 10)
                ZStack {
                    Circle()
                        .fill(tint.opacity(0.18))
                        .frame(width: 26, height: 26)
                    Image(systemName: symbol)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(tint)
                }
                Rectangle()
                    .fill(isLast ? Color.clear : Color.secondary.opacity(0.22))
                    .frame(width: 2)
                    .frame(maxHeight: .infinity)
            }
            .frame(width: 26)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if let author {
                        Avatar(initials: author.initials, seed: author.id.rawValue, size: 18)
                    }
                    Text(authorName ?? String(localized: L10n.appName))
                        .font(.caption.weight(.semibold))
                    Text(verbatim: "·")
                        .font(.caption)
                        .foregroundStyle(.tertiaryText)
                    RelativeTimeText(entry.created)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                    Spacer(minLength: 0)
                }

                if entry.kind == .status, let to = entry.toStatus {
                    // Said as a sentence rather than as two chips: "moved it to
                    // Fixed" is what happened, and a pair of pills makes the
                    // reader assemble that themselves.
                    Text(entry.fromStatus.map { from in
                        String(localized: L10n.issuesMovedFromTo(
                            String(localized: from.title),
                            String(localized: to.title)
                        ))
                    } ?? String(localized: L10n.issuesMovedTo(String(localized: to.title))))
                    .font(.footnote)
                    .foregroundStyle(.primary)
                }

                if let body = entry.body, !body.isEmpty {
                    Text(body)
                        .font(.subheadline)
                        .foregroundStyle(entry.kind == .comment ? .primary : Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !visiblePhotos.isEmpty {
                    CommentPhotoRow(photos: visiblePhotos) { onOpenPhoto(visiblePhotos, $0) }
                }
            }
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .contextMenu {
                if canRemove {
                    Button(role: .destructive, action: onRemove) {
                        Label { Text(L10n.commonDelete) } icon: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
        }
        // A note with pictures keeps them as buttons of their own.
        .accessibilityElement(children: visiblePhotos.isEmpty ? .combine : .contain)
    }
}

private extension Binding {
    /// A non-optional view of an optional binding that never traps: it reads
    /// `fallback` once the value is gone, and drops writes made after that so a
    /// field still typing into a dismissed sheet cannot present it again.
    func holding<Wrapped: Equatable>(_ fallback: Wrapped) -> Binding<Wrapped> where Value == Wrapped? {
        self[dynamicMember: \Optional<Wrapped>[holding: Fallback(value: fallback)]]
    }
}

/// A key-path subscript argument has to be `Hashable`; equality is what
/// SwiftUI compares, so the constant hash is correct, merely unhelpful.
private struct Fallback<Wrapped: Equatable>: Hashable {
    let value: Wrapped
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.value == rhs.value }
    func hash(into hasher: inout Hasher) {}
}

private extension Optional where Wrapped: Equatable {
    subscript(holding fallback: Fallback<Wrapped>) -> Wrapped {
        get { self ?? fallback.value }
        set { if self != nil { self = newValue } }
    }
}
