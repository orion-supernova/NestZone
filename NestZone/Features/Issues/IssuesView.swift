import ComposableArchitecture
import SwiftUI

/// House problems.
///
/// One screen with four faces. The order is deliberate: the board comes first
/// because "how is the house doing, and what should I look at" is the question
/// somebody opens this to answer — the list, the map and the history are the
/// evidence for it.
public struct IssuesView: View {
    @Bindable var store: StoreOf<IssuesFeature>

    @Environment(\.theme) private var theme
    @Environment(\.glassListStyle) private var listStyle
    @Environment(\.dynamicTypeSize) private var typeSize
    @LivePlace private var place
    @Shared(.pro) private var pro
    /// Problems this person marked fixed from a row, for the repair.
    @State private var repairs = 0
    @Namespace private var glass
    /// The row with its delete button showing, if any. Held here rather than in
    /// each row so opening one closes the last, as the system list does.
    @State private var revealedID: IssueID?
    @FocusState private var isSearchFocused: Bool
    /// A row's "move it along" from its menu, and whether that move was to
    /// Fixed — for the haptic.
    @State private var advances = 0
    @State private var advancedToFixed = false

    public init(store: StoreOf<IssuesFeature>) {
        self.store = store
    }

    public var body: some View {
        ScrollView {
            LazyVStack(spacing: Metrics.sectionSpacing) {
                VStack(spacing: 0) {
                    IssuesSceneryRow(store: store)
                    Staged(1) { sectionPicker }
                }

                Staged(2, fades: false) {
                    Group {
                        switch store.section {
                        case .board: board
                        case .list: list
                        case .rooms: rooms
                        case .history: history
                        case .home: HomeRecordsView(store: store.scope(state: \.records, action: \.records))
                        }
                    }
                    // Each face is its own view, not four states of one.
                    //
                    // Without the id all four branches share an identity: SwiftUI
                    // swaps the content in place, so the transition below never has
                    // an insertion to run and none of the `appear` staggers inside
                    // ever sees a second `onAppear`. It rebuilds the subtree on each
                    // switch, which is the price of the effect and a fair one — the
                    // switch is a deliberate tap and each face is a handful of cards.
                    .id(store.section)
                    // Faces cross-dissolve and lift rather than sliding: they are
                    // four views of one house, not four places.
                    .transition(.opacity.combined(with: .offset(y: 10)))
                }
            }
            .padding(.bottom, Metrics.scrollBottomInset)
            .animation(Motion.spring, value: store.section)
        }
        .background(Backdrop(tint: theme.accent))
        .scrollDismissesKeyboard(.interactively)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle(Text(L10n.managementModuleMaintenanceTitle))
        .navigationBarTitleDisplayMode(.inline)
        .segmentToolbar {
            ToolbarItem(placement: .topBarLeading) { HouseStatsButton() }
            ToolbarItem(placement: .topBarTrailing) {
                if store.section == .home {
                    // On the Home face the add is a choice of three.
                    Menu {
                        Button { store.send(.records(.addAssetTapped)) } label: {
                            Label { Text(L10n.recAssetNewTitle) } icon: { Image(systemName: "washer") }
                        }
                        Button { store.send(.records(.addJobTapped)) } label: {
                            Label { Text(L10n.recJobNewTitle) } icon: { Image(systemName: "calendar.badge.clock") }
                        }
                        Button { store.send(.records(.addContactTapped)) } label: {
                            Label { Text(L10n.recContactNewTitle) } icon: { Image(systemName: "person.crop.circle.badge.plus") }
                        }
                    } label: {
                        Image(systemName: "plus").barAddInk()
                    }
                    .accessibilityLabel(Text(L10n.recAddToHome))
                    .proLocked(.issues, placement: .inset)
                } else {
                    Button { store.send(.addTapped) } label: {
                        Image(systemName: "plus").barAddInk()
                    }
                    .accessibilityLabel(Text(L10n.issuesReport))
                    .proLocked(.issues, placement: .inset)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if store.isSelecting {
                PrimaryButton(
                    L10n.recShareSelected(store.selectedOpenCount),
                    symbol: "link"
                ) { store.send(.shareSelectedTapped) }
                .disabled(store.selectedOpenCount == 0)
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.bottom, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if let pending = store.pendingDeletion {
                UndoToast(L10n.issuesDeleted(pending.title)) {
                    store.send(.undoDeleteTapped)
                }
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.bottom, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        // The house is entirely in order. The one thing on this screen worth
        // being smug about.
        .overlay { ConfettiBurst(trigger: store.allClearCelebration) }
        .overlay { RepairMoment(trigger: repairs) }
        // A tick for moving a problem along from its row; something firmer
        // when the move is to Fixed.
        .sensoryFeedback(trigger: advances) { advancedToFixed ? .success : .selection }
        .animation(Motion.spring, value: store.pendingDeletion)
        .task { await store.send(.task).finish() }
        .stagedBuild(2)
        // A house without Plus: locked when there is nothing here, read-only
        // under a banner when there is.
        .proModule(.issues, hasData: !store.issues.isEmpty, isLoaded: store.hasLoaded)
        .alert($store.scope(state: \.alert, action: \.alert))
        .hostedSheet(item: $store.scope(state: \.compose, action: \.compose)) { store in
            IssueComposerSheet(store: store)
        }
        .hostedSheet(item: $store.scope(state: \.share, action: \.share)) { store in
            IssueShareSheet(store: store)
        }
        .navigationDestination(item: $store.scope(state: \.detail, action: \.detail)) { store in
            IssueDetailView(store: store)
        }
    }

    // MARK: - Chrome

    /// The four faces, as a sliding pill.
    ///
    /// Hand-rolled rather than a `.segmented` picker: the pill has to carry the
    /// theme accent and glide between slots, and a system segmented control on
    /// glass draws its own opaque track underneath the blur.
    private var sectionPicker: some View {
        InnerSwitch(
            options: Array(IssuesFeature.State.Section.allCases),
            selected: store.section,
            title: { $0.title },
            symbol: { $0.symbol }
        ) { store.send(.sectionSelected($0)) }
    }

    // MARK: - Board

    @ViewBuilder
    private var board: some View {
        if store.isLoading && !store.hasLoaded {
            boardSkeleton
        } else if store.isBlank {
            EmptyStateView(
                title: L10n.issuesEmptyTitle,
                message: L10n.issuesEmptyMessage,
                symbol: "wrench.and.screwdriver",
                action: .init(title: L10n.issuesReportFirst) { store.send(.addTapped) },
                isCompact: true
            )
            .padding(.top, 24)
        } else {
            VStack(spacing: Metrics.sectionSpacing) {
                // On paper the board is three counts, then what is being fixed
                // and what nobody has taken, each on its own sheet; between
                // them they hold everything open.
                if place != nil {
                    tiles.appear(0)
                    if !beingFixed.isEmpty {
                        problemSheet(L10n.listsSheetFixing, beingFixed, tone: .plain, seesAll: true).appear(1)
                    }
                    if !store.unassigned.isEmpty {
                        // Only one row on the board may keep breathing.
                        problemSheet(
                            L10n.listsSheetNobody, sortedUnassigned, tone: .sun, seesAll: beingFixed.isEmpty,
                            leads: Self.leadUrgent(in: beingFixed) == nil
                        )
                        .appear(2)
                    }
                }
                healthHero.appear(place == nil ? 0 : 3)

                if place == nil, !store.needsAttention.isEmpty {
                    attentionSection.appear(1)
                }
                if !store.goneQuiet.isEmpty {
                    quietSection.appear(2)
                }
                if place == nil, !store.unassigned.isEmpty {
                    unassignedSection.appear(3)
                }
                if !store.summary.repeats.isEmpty {
                    repeatsCard.appear(4)
                }
            }
            .padding(.horizontal, Metrics.screenPadding)
        }
    }

    private var beingFixed: [HouseIssue] {
        IssuesFeature.State.sorted(store.openIssues.filter { $0.assignedTo != nil }, by: .attention)
    }

    private var sortedUnassigned: [HouseIssue] {
        IssuesFeature.State.sorted(store.unassigned, by: .attention)
    }

    /// Open, being fixed, nobody's: big numbers on paper, one under the other
    /// for large text. Each opens the list.
    private var tiles: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            tile(store.openIssues.count, L10n.listsTileOpen, tone: .plain)
            tile(beingFixed.count, L10n.listsTileFixing, tone: .sky)
            tile(store.unassigned.count, L10n.listsTileNobody, tone: .rose)
        }
    }

    private func tile(_ count: Int, _ label: LocalizedStringResource, tone: PaperTone) -> some View {
        Button {
            store.send(.filtersCleared)
            store.send(.sectionSelected(.list))
        } label: {
            VStack(spacing: 2) {
                Text(count, format: .number)
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(count)))
                Text(label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 6)
            .glassCard()
            .paperTone(tone)
        }
        .buttonStyle(.pressable)
        .fixedSize(horizontal: false, vertical: true)
        .animation(Motion.dataDraw, value: count)
        .accessibilityElement(children: .combine)
    }

    private func problemSheet(
        _ title: LocalizedStringResource, _ issues: [HouseIssue], tone: PaperTone, seesAll: Bool,
        leads: Bool = true
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .displayFont(.title3)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if seesAll {
                    Button { store.send(.sectionSelected(.list)) } label: {
                        Text(L10n.commonSeeAll).font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(.accentText)
                }
            }
            .padding(.horizontal, 4)
            rowStack(issues, leads: leads, tone: tone)
        }
    }

    private var boardSkeleton: some View {
        VStack(spacing: Metrics.sectionSpacing) {
            SkeletonBlock(cornerRadius: Metrics.cardRadius)
                .frame(height: 210)
            SkeletonList(rows: 3, height: 72)
        }
        .padding(.horizontal, Metrics.screenPadding)
        .redacted(reason: .placeholder)
    }

    /// How the house is holding up. The reason this screen exists.
    private var healthHero: some View {
        VStack(spacing: 16) {
            HStack(alignment: .center, spacing: 18) {
                HouseHealthRing(
                    health: store.summary.health,
                    openCount: store.summary.open
                )

                VStack(alignment: .leading, spacing: 6) {
                    Text(store.isAllClear
                        ? L10n.issuesAllClearTitle
                        : L10n.issuesOpenTitle(store.summary.open))
                        .font(.headline)
                        .contentTransition(.numericText())

                    Text(store.isAllClear
                        ? L10n.issuesAllClearMessage
                        : L10n.issuesOpenMessage)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    if !store.isAllClear {
                        FlowLayout(spacing: 6, lineSpacing: 6) {
                            if store.summary.urgent > 0 {
                                Badge(
                                    String(localized: L10n.issuesUrgentCount(store.summary.urgent)),
                                    tint: Palette.danger,
                                    symbol: "exclamationmark.octagon.fill"
                                )
                            }
                            if store.summary.overdue > 0 {
                                Badge(
                                    String(localized: L10n.issuesOverdueCount(store.summary.overdue)),
                                    tint: Palette.warning,
                                    symbol: "clock.badge.exclamationmark.fill"
                                )
                            }
                            if store.summary.unassigned > 0 {
                                Badge(
                                    String(localized: L10n.issuesUnassignedCount(store.summary.unassigned)),
                                    tint: Palette.textSecondary,
                                    symbol: "person.crop.circle.badge.questionmark"
                                )
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !store.summary.bySeverity.isEmpty {
                SeveritySplitBar(
                    counts: store.summary.bySeverity,
                    total: store.summary.open,
                    selection: Binding(
                        get: { store.severityFilter },
                        set: { severity in
                            // Picking a slice is picking a filter, and a filter
                            // only means something on the face that has a list.
                            store.send(.severityFilterTapped(severity))
                            if severity != nil { store.send(.sectionSelected(.list)) }
                        }
                    )
                )
            }

            if store.summary.fixedThisMonth > 0 {
                // The good news, and the only place on the board that carries
                // any. A screen that only ever counts what is wrong is a screen
                // a household stops opening.
                Label {
                    Text(L10n.issuesFixedThisMonth(store.summary.fixedThisMonth))
                } icon: {
                    Image(systemName: "checkmark.seal.fill")
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(Palette.successText)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .glassCard(tinted: (store.isAllClear ? Palette.success : theme.accent).opacity(0.12))
        .animation(Motion.spring, value: store.summary)
        .accessibilityElement(children: .contain)
    }

    private var attentionSection: some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(
                L10n.issuesAttentionTitle,
                subtitle: L10n.issuesAttentionSubtitle,
                symbol: "exclamationmark.triangle.fill"
            ) {
                Button { store.send(.sectionSelected(.list)) } label: {
                    Text(L10n.commonSeeAll).font(.footnote.weight(.medium))
                }
            }
            rowStack(store.needsAttention)
        }
    }

    private var quietSection: some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(
                L10n.issuesQuietTitle,
                subtitle: L10n.issuesQuietSubtitle,
                symbol: "zzz"
            )
            // Under the attention list on the same board, so only one of the
            // two may hold the breathing row.
            rowStack(
                Array(store.goneQuiet.prefix(3)),
                leads: place == nil && Self.leadUrgent(in: store.needsAttention) == nil
            )
        }
    }

    /// Problems with nobody's name on them.
    ///
    /// A rail of chips rather than full rows: the point is not to read them, it
    /// is to notice how many there are and put a name against one. Tapping goes
    /// straight to the problem, where the assignee picker is.
    private var unassignedSection: some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(
                L10n.issuesUnassignedTitle,
                subtitle: L10n.issuesUnassignedSubtitle,
                symbol: "person.crop.circle.badge.questionmark"
            )
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(store.unassigned.prefix(8)) { issue in
                        Button { store.send(.issueTapped(issue.id)) } label: {
                            HStack(spacing: 6) {
                                Image(systemName: issue.category.symbol)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(issue.severity.tint)
                                Text(issue.title)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .contentShape(.capsule)
                        }
                        .buttonStyle(.pressable)
                        .glassEffect(.regular.interactive(), in: .capsule)
                    }
                }
                .padding(.horizontal, 1)
            }
            .scrollIndicators(.hidden)
        }
    }

    /// Where this house keeps going wrong.
    ///
    /// The one thing a list of problems cannot tell you by being read: that the
    /// kitchen plumbing has now been dealt with three times. Tapping filters the
    /// list to that room, which is the only useful next step.
    private var repeatsCard: some View {
        GlassCard(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(
                    L10n.issuesRepeatsTitle,
                    subtitle: L10n.issuesRepeatsSubtitle,
                    symbol: "arrow.triangle.2.circlepath"
                )

                VStack(spacing: 10) {
                    ForEach(store.summary.repeats) { entry in
                        Button {
                            store.send(.areaFilterTapped(entry.area))
                            store.send(.categoryFilterTapped(entry.category))
                            store.send(.statusFilterTapped(nil))
                            store.send(.sectionSelected(.list))
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: entry.area.symbol)
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.accentText)
                                    .frame(width: 30, height: 30)
                                    .background(theme.accent.opacity(0.14), in: .circle)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(entry.area.title)
                                        .font(.subheadline.weight(.medium))
                                    Text(entry.category.title)
                                        .font(.caption)
                                        .foregroundStyle(.secondaryText)
                                }

                                Spacer(minLength: 4)

                                Badge(
                                    String(localized: L10n.issuesRepeatsCount(entry.count)),
                                    tint: entry.count >= 3 ? Palette.warning : Palette.textSecondary
                                )
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(Palette.accessory)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
        }
    }

    // MARK: - List

    /// The way into a landlord link: pick some open problems, then share. In
    /// the content, not the bar, which already has its two items.
    @ViewBuilder
    private var shareRow: some View {
        if !store.openIssues.isEmpty {
            HStack {
                Button {
                    store.send(store.isSelecting ? .selectDoneTapped : .selectTapped)
                } label: {
                    Label {
                        Text(store.isSelecting ? L10n.commonDone : L10n.recShareWithLandlord)
                    } icon: {
                        Image(systemName: store.isSelecting ? "checkmark" : "link")
                    }
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 34)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                Spacer()
            }
        }
    }

    @ViewBuilder
    private var list: some View {
        VStack(spacing: Metrics.stackSpacing) {
            searchField
            filterRow
            listTotal
            shareRow
        }
        .padding(.horizontal, Metrics.screenPadding)

        if store.isLoading && !store.hasLoaded {
            SkeletonList(rows: 6, height: 72)
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.top, Metrics.stackSpacing)
        } else if store.filtered.isEmpty {
            EmptyStateView(
                title: store.isFiltering
                    ? L10n.issuesNoMatchesTitle
                    : L10n.issuesNothingOpenTitle,
                message: store.isFiltering
                    ? L10n.issuesNoMatchesMessage
                    : L10n.issuesNothingOpenMessage,
                symbol: store.isFiltering
                    ? "line.3.horizontal.decrease.circle"
                    : "checkmark.seal",
                action: store.isFiltering
                    ? .init(title: L10n.issuesClearFilters) { store.send(.filtersCleared) }
                    : .init(title: L10n.issuesReport) { store.send(.addTapped) },
                isCompact: true
            )
            .padding(.top, 24)
        } else {
            rowStack(store.filtered)
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.top, Metrics.stackSpacing)
                .animation(Motion.spring, value: store.filtered)
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondaryText)
            TextField(text: $store.search) {
                Text(L10n.issuesSearchPlaceholder)
            }
            .focused($isSearchFocused)
            .segmentFocus($isSearchFocused)
            .submitLabel(.search)
            .textInputAutocapitalization(.never)
            if !store.search.isEmpty {
                Button { store.send(.binding(.set(\.search, ""))) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(Palette.accessory)
                }
                .buttonStyle(.plain)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel(Text(L10n.commonCancel))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassEffect(.regular.interactive(), in: .capsule)
        .animation(Motion.fade, value: store.search.isEmpty)
    }

    /// The filters, on one scrolling rail.
    ///
    /// Sort lives here too rather than in the toolbar: it is the same act —
    /// "show me this list differently" — and splitting the two across the screen
    /// is how people stop finding either.
    private var filterRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                sortMenu

                Chip(
                    String(localized: L10n.issuesFilterMine),
                    symbol: "person.fill",
                    isSelected: store.mineOnly
                ) { store.send(.mineToggled) }

                if store.statusFilter != nil || store.summary.closed > 0 {
                    statusMenu
                }

                ForEach(IssueSeverity.allCases.reversed()) { severity in
                    if store.summary.count(of: severity) > 0 || store.severityFilter == severity {
                        Chip(
                            String(localized: severity.title),
                            symbol: severity.symbol,
                            isSelected: store.severityFilter == severity
                        ) { store.send(.severityFilterTapped(severity)) }
                    }
                }

                ForEach(store.presentAreas) { area in
                    Chip(
                        String(localized: area.title),
                        symbol: area.symbol,
                        isSelected: store.areaFilter == area
                    ) { store.send(.areaFilterTapped(area)) }
                }

                ForEach(store.presentCategories) { category in
                    Chip(
                        String(localized: category.title),
                        symbol: category.symbol,
                        isSelected: store.categoryFilter == category
                    ) { store.send(.categoryFilterTapped(category)) }
                }
            }
            .padding(.horizontal, 1)
        }
        .scrollIndicators(.hidden)
    }

    private var sortMenu: some View {
        Menu {
            ForEach(IssuesFeature.State.Sort.allCases) { sort in
                Button { store.send(.sortSelected(sort)) } label: {
                    Label {
                        Text(sort.title)
                    } icon: {
                        Image(systemName: store.sort == sort ? "checkmark" : sort.symbol)
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.caption.weight(.semibold))
                Text(store.sort.title)
                    .font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(Color.primary)
            .glassEffect(.regular.interactive(), in: .capsule)
            .contentShape(.capsule)
        }
        .accessibilityLabel(Text(L10n.issuesSortLabel))
    }

    /// The one filter that reaches past the open problems.
    ///
    /// Separated from the rest because it changes what the list *is* rather than
    /// narrowing it: everything else filters what is outstanding, and this is
    /// how you go and look at something already settled without leaving the
    /// list you are in.
    private var statusMenu: some View {
        Menu {
            Button { store.send(.statusFilterTapped(nil)) } label: {
                Label {
                    Text(L10n.issuesFilterOpen)
                } icon: {
                    Image(systemName: store.statusFilter == nil ? "checkmark" : "tray.full")
                }
            }
            Divider()
            ForEach(IssueStatus.allCases) { status in
                Button { store.send(.statusFilterTapped(status)) } label: {
                    Label {
                        Text(status.title)
                    } icon: {
                        Image(systemName: store.statusFilter == status ? "checkmark" : status.symbol)
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: store.statusFilter?.symbol ?? "tray.full")
                    .font(.caption.weight(.semibold))
                Text(store.statusFilter?.title ?? L10n.issuesFilterOpen)
                    .font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(store.statusFilter == nil ? Color.primary : Color.primary)
            .background {
                if let status = store.statusFilter {
                    Capsule().fill(status.tint.opacity(0.3))
                }
            }
            .glassEffect(store.statusFilter == nil ? .regular.interactive() : .identity, in: .capsule)
            .contentShape(.capsule)
        }
        .animation(Motion.spring, value: store.statusFilter)
        .accessibilityLabel(Text(L10n.issuesFilterStatusLabel))
    }

    /// What the list currently holds. Has to move when a filter is applied, or
    /// the filter looks like it did nothing.
    private var listTotal: some View {
        HStack {
            Text(store.isFiltering ? L10n.issuesFilteredCount : L10n.issuesShowingCount)
                .font(.caption)
                .foregroundStyle(.secondaryText)
            Spacer(minLength: 8)
            Text(store.filtered.count, format: .number)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .contentTransition(.numericText())
            if store.isFiltering {
                Button { store.send(.filtersCleared) } label: {
                    Text(L10n.issuesClearFilters)
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.accentText)
                .transition(.opacity)
            }
        }
        .animation(Motion.fade, value: store.isFiltering)
    }

    // MARK: - Rooms

    @ViewBuilder
    private var rooms: some View {
        VStack(spacing: Metrics.sectionSpacing) {
            SectionHeader(
                L10n.issuesRoomsTitle,
                subtitle: L10n.issuesRoomsSubtitle,
                symbol: "map"
            )

            GlassGroup(spacing: 16) {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 104), spacing: Metrics.stackSpacing)],
                    spacing: Metrics.stackSpacing
                ) {
                    ForEach(Array(store.roomOrder.enumerated()), id: \.element) { index, area in
                        RoomTile(
                            area: area,
                            count: store.state.count(in: area),
                            peak: store.busiestRoomCount,
                            isSelected: store.areaFilter == area
                        ) { store.send(.areaFilterTapped(area)) }
                        // Staggered for the first screenful only. A lazy grid
                        // builds the rest as they scroll in, and a tile that
                        // waits its place in a queue that has long since
                        // finished arrives late rather than in order.
                        .appear(index < 8 ? index : 0)
                    }
                }
            }

            if let area = store.areaFilter {
                let inRoom = store.filtered
                VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
                    SectionHeader(area.title, symbol: area.symbol) {
                        Button { store.send(.reportInRoomTapped(area)) } label: {
                            Label { Text(L10n.issuesReport) } icon: {
                                Image(systemName: "plus")
                            }
                            .font(.footnote.weight(.medium))
                        }
                        .proLocked(.issues)
                    }
                    if inRoom.isEmpty {
                        Text(L10n.issuesRoomClear(String(localized: area.title)))
                            .font(.footnote)
                            .foregroundStyle(.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        rowStack(inRoom)
                    }
                }
                .transition(.opacity.combined(with: .offset(y: 8)))
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
        .animation(Motion.spring, value: store.areaFilter)
    }

    // MARK: - History

    @ViewBuilder
    private var history: some View {
        VStack(spacing: Metrics.sectionSpacing) {
            historyDigest

            if store.history.isEmpty {
                EmptyStateView(
                    title: L10n.issuesHistoryEmptyTitle,
                    message: L10n.issuesHistoryEmptyMessage,
                    symbol: "clock.arrow.circlepath",
                    isCompact: true
                )
                .padding(.top, 12)
            } else {
                VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
                    SectionHeader(L10n.issuesHistoryTitle, symbol: "checkmark.seal")
                    GlassList {
                        ForEach(store.history) { issue in
                            SettledRow(
                                issue: issue,
                                resolvedByName: store.state.name(for: issue.resolvedBy),
                                glass: glass
                            ) { store.send(.issueTapped(issue.id)) }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
    }

    /// What this house has actually cost, and how fast it gets sorted.
    private var historyDigest: some View {
        GlassCard(padding: 18) {
            VStack(alignment: .leading, spacing: 16) {
                SectionHeader(
                    L10n.issuesUpkeepTitle,
                    subtitle: L10n.issuesUpkeepSubtitle,
                    symbol: "chart.line.uptrend.xyaxis"
                )

                HStack(spacing: 12) {
                    digestFigure(
                        value: Text(store.summary.fixedThisMonth, format: .number),
                        label: L10n.issuesDigestFixedMonth,
                        tint: Palette.success
                    )
                    Divider().frame(height: 34).opacity(0.4)
                    digestFigure(
                        value: store.summary.medianFixDays.map { days in
                            Text(L10n.issuesDigestDays(days))
                        } ?? Text(verbatim: "–"),
                        label: L10n.issuesDigestTypicalFix,
                        tint: theme.accent
                    )
                    Divider().frame(height: 34).opacity(0.4)
                    digestFigure(
                        value: Text(Money.compactText(
                            store.summary.repairSpentYear,
                            currency: store.summary.repairCurrency ?? Money.deviceDefault
                        )),
                        label: L10n.issuesDigestSpentYear,
                        tint: Palette.warning
                    )
                }

                if store.summary.repairSpentMonth > 0 {
                    Text(L10n.issuesDigestSpentMonth(Money.text(
                        store.summary.repairSpentMonth,
                        currency: store.summary.repairCurrency ?? Money.deviceDefault
                    )))
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                }
            }
        }
    }

    private func digestFigure(
        value: Text,
        label: LocalizedStringResource,
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            value
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(.primary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondaryText)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Rows

    /// - Parameter leads: whether this stack may hold the one urgent row on
    ///   screen that keeps breathing. The board passes `false` to every stack
    ///   after one that already has it.
    ///
    /// In a place the rows share one sheet of `tone`; in the plain look they
    /// are the glass cards they were.
    private func rowStack(_ issues: [HouseIssue], leads: Bool = true, tone: PaperTone = .plain) -> some View {
        let lead = leads ? Self.leadUrgent(in: issues) : nil
        let style = place == nil ? listStyle : listStyle.with(rowGap: 0)
        return GlassList(style: style) {
            ForEach(Array(issues.enumerated()), id: \.element.id) { index, issue in
                IssueRow(
                    issue: issue,
                    assigneeName: issue.assignedTo.map { store.state.name(for: $0) },
                    isAffected: issue.isAffected(store.currentUserID),
                    isLead: issue.id == lead,
                    position: place == nil ? nil : PaperRowPosition(index: index, count: issues.count),
                    tone: tone,
                    onClaim: claim(issue),
                    revealedID: $revealedID,
                    glass: glass,
                    onTap: {
                        if store.isSelecting {
                            if issue.isOpen { store.send(.selectToggled(issue.id)) }
                        } else {
                            store.send(.issueTapped(issue.id))
                        }
                    },
                    onMeToo: { store.send(.meTooTapped(issue.id)) },
                    onAdvance: {
                        // Counted here, so the haptic answers this person's
                        // tap and not a push that moved the same problem.
                        advancedToFixed = issue.status.next == .fixed
                        advances += 1
                        // A house without Plus gets the paywall, not a repair.
                        if advancedToFixed, pro.isPro { repairs += 1 }
                        store.send(.advanceTapped(issue.id))
                    },
                    onDelete: { store.send(.deleteTapped(issue.id)) }
                )
                .overlay(alignment: .trailing) {
                    if store.isSelecting && issue.isOpen {
                        let isOn = store.selected.contains(issue.id)
                        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(isOn ? theme.accent : Palette.accessory)
                            .padding(.trailing, 12)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityAddTraits(store.isSelecting && store.selected.contains(issue.id) ? .isSelected : [])
            }
        }
        .animation(Motion.fade, value: store.isSelecting)
    }

    /// "I'll handle it" for a row, where there is something to take on.
    private func claim(_ issue: HouseIssue) -> (() -> Void)? {
        guard place != nil, !store.isSelecting, issue.isOpen, issue.assignedTo == nil,
              store.currentUserID != nil else { return nil }
        return { store.send(.claimTapped(issue.id)) }
    }

    /// The one urgent, open problem in a list allowed to keep breathing: the
    /// first one listed. Every urgent row pulsing at once is a screen shouting.
    private static func leadUrgent(in issues: [HouseIssue]) -> IssueID? {
        issues.first { $0.severity.demandsAttention && $0.isOpen }?.id
    }
}

/// The street, with a window lit for everything that is wrong.
private struct IssuesSceneryRow: View {
    let store: StoreOf<IssuesFeature>
    @LivePlace private var place

    var body: some View {
        // Nothing at all in the plain look, not an empty row.
        if place != nil {
            PlaceScenery(RooftopScenery.self, model: model)
                .padding(.bottom, Metrics.stackSpacing)
        }
    }

    /// One window for each room with something open. A problem with no room of
    /// its own gets a window to itself.
    private var model: RooftopScenery.Model {
        var urgent: [String: Bool] = [:]
        for issue in store.issues where issue.isOpen {
            let room = issue.area == .other ? issue.id.rawValue : issue.area.rawValue
            urgent[room] = urgent[room] == true || issue.severity == .urgent
        }
        let rooms = urgent.sorted {
            $0.value != $1.value ? $0.value : $0.key < $1.key
        }
        return RooftopScenery.Model(
            windows: rooms.prefix(RooftopScenery.Model.capacity).map {
                .init(seed: HomePaper.seed($0.key), isUrgent: $0.value)
            },
            isLoaded: store.hasLoaded
        )
    }
}

// MARK: - One problem

/// One thing that is wrong with the house.
///
/// Four facts, in the order they are wanted: how bad it is (the colour), what it
/// is, where it is and how long it has been like that. Everything else — the
/// parts still to buy, what it has cost, who has agreed — is a badge, because a
/// row that reads as a paragraph is a row nobody reads.
private struct IssueRow: View {
    let issue: HouseIssue
    /// `nil` when nobody has taken it on, which is itself worth showing.
    let assigneeName: String?
    let isAffected: Bool
    /// Whether this is the one urgent row on screen that keeps breathing.
    let isLead: Bool
    let position: PaperRowPosition?
    let tone: PaperTone
    /// "I'll handle it", where nobody has yet.
    let onClaim: (() -> Void)?
    @Binding var revealedID: IssueID?
    let glass: Namespace.ID
    let onTap: () -> Void
    let onMeToo: () -> Void
    let onAdvance: () -> Void
    let onDelete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.theme) private var theme

    private var isUrgent: Bool { issue.severity.demandsAttention && issue.isOpen }

    var body: some View {
        SwipeToDelete(
            isRevealed: Binding(
                get: { revealedID == issue.id },
                set: { revealedID = $0 ? issue.id : nil }
            ),
            onDelete: onDelete
        ) {
            // Not a `Button`: it sits in a ScrollView *and* inside a swipe
            // gesture, and a button holds the touch on the way down while it
            // decides what the press is going to be — so neither the scroll nor
            // the swipe could start under a finger that landed on a row. A
            // `TapGesture` fails the instant the finger moves.
            card
                .contentShape(.rect)
                .onTapGesture(perform: onTap)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, onTap)
                .contextMenu {
                    if let next = issue.status.next {
                        Button(action: onAdvance) {
                            Label {
                                Text(issue.status.advanceTitle)
                            } icon: {
                                Image(systemName: next.symbol)
                            }
                        }
                    }
                    Button(action: onMeToo) {
                        Label {
                            Text(isAffected ? L10n.issuesMeTooUndo : L10n.issuesMeTooAdd)
                        } icon: {
                            Image(systemName: isAffected ? "hand.raised.slash" : "hand.raised")
                        }
                    }
                    Button(role: .destructive, action: onDelete) {
                        Label { Text(L10n.commonDelete) } icon: {
                            Image(systemName: "trash")
                        }
                    }
                }
        }
    }

    private var card: some View {
        HStack(spacing: 12) {
            leading

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(issue.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if issue.isUnderWarranty {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.caption2)
                            .foregroundStyle(Palette.success)
                            .accessibilityLabel(Text(L10n.issuesUnderWarranty))
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Image(systemName: issue.area.symbol)
                        .font(.system(size: 9))
                    whereItStands
                }
                .font(.caption)
                .foregroundStyle(.secondaryText)

                if !badges.isEmpty {
                    // Each badge stays whole and the row wraps between them: an
                    // HStack squeezed four of them until "chore" broke into
                    // "chor / e" once the text grew to caption size.
                    FlowLayout(spacing: 8, lineSpacing: 4) {
                        ForEach(badges, id: \.id) { badge in
                            HStack(spacing: 3) {
                                Image(systemName: badge.symbol)
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(badge.tint)
                                Text(badge.text)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .fixedSize()
                            .foregroundStyle(.secondaryText)
                        }
                    }
                    .padding(.top, 1)
                }

                if let onClaim {
                    Button(action: onClaim) {
                        Text(L10n.homeHeroClaim)
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.onAccent)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 34)
                            .background(theme.accentFill, in: .capsule)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.pressable)
                    .padding(.top, 6)
                }
            }

            Spacer(minLength: 4)

            trailing
        }
        // No lean on this row: interactive glass tracks the finger from
        // touch-down, and this row's finger belongs to `SwipeToDelete`. The two
        // race for the same touch — sometimes the swipe wins, sometimes the
        // glass does, which is worse than either. Tap-only rows keep the lean
        // from `GlassListStyle.default`.
        .modifier(IssueRowSurface(position: position, tone: tone))
        .contentShape(.rect)
        .glassEffectID(issue.id.rawValue, in: glass)
        .accessibilityElement(children: .combine)
        .accessibilityActions {
            if let onClaim {
                Button(action: onClaim) { Text(L10n.homeHeroClaim) }
            }
        }
    }

    /// "Kitchen · Booked · Oskar" as one text, so a narrow row breaks between
    /// the words: side by side, Turkish came out as "Mutfa / k".
    private var whereItStands: Text {
        let status = Text(issue.status.title).foregroundStyle(.primary)
        guard let assigneeName else { return Text("\(Text(issue.area.title)) · \(status)") }
        return Text("\(Text(issue.area.title)) · \(status) · \(Text(verbatim: assigneeName))")
    }

    /// The photo when there is one, and the category on its severity colour
    /// when there is not. A picture of the actual leak identifies a row faster
    /// than any label, which is the entire argument for photos being here.
    private var leading: some View {
        ZStack {
            if let thumbnail = issue.thumbnailURL, let url = URL(string: thumbnail) {
                // On disk, like a face. This is the most-drawn picture in the
                // app after an avatar — every row of the board, every time it
                // is opened — and `.session` leaves whether it survives a
                // relaunch to the `Cache-Control` header on a signed storage
                // URL. A downsampled 44-point thumbnail is a few kilobytes on
                // disk and the difference between a board that is drawn and a
                // board that is fetched.
                RemoteImage(
                    url: url,
                    targetSize: CGSize(width: 44, height: 44),
                    persistence: .disk
                ) {
                    Rectangle().fill(issue.severity.tint.opacity(0.16))
                }
                .frame(width: 44, height: 44)
                .clipShape(.rect(cornerRadius: 11, style: .continuous))
            } else {
                Image(systemName: issue.category.symbol)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(issue.severity.tint)
                    // Every other urgent row takes one breath as it arrives
                    // and then keeps still.
                    .symbolEffect(
                        .breathe,
                        options: .nonRepeating,
                        isActive: isUrgent && !isLead && !reduceMotion
                    )
                    .frame(width: 44, height: 44)
                    .background(
                        issue.severity.tint.opacity(0.16),
                        in: .rect(cornerRadius: 11, style: .continuous)
                    )
            }
        }
        // Only a problem that has already gone wrong is allowed to move, and
        // only the first of them keeps moving.
        .pulse(isUrgent && isLead)
        .overlay(alignment: .topTrailing) {
            if issue.photoCount > 1 {
                Text(issue.photoCount, format: .number)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(.black.opacity(0.55), in: .capsule)
                    .offset(x: 4, y: -4)
            }
        }
    }

    @ViewBuilder
    private var trailing: some View {
        VStack(alignment: .trailing, spacing: 4) {
            if issue.isOverdue, let days = issue.daysUntilDue() {
                Badge(
                    String(localized: L10n.issuesOverdueBy(-days)),
                    tint: Palette.danger,
                    symbol: "clock.badge.exclamationmark.fill"
                )
            } else if let days = issue.daysUntilDue(), issue.isOpen, days <= 7 {
                Badge(
                    String(localized: days == 0 ? L10n.issuesDueToday : L10n.issuesDueIn(days)),
                    tint: Palette.warning
                )
            } else if issue.isOpen, issue.ageDays > 0 {
                // Only once it has actually been standing a day. "0d old" on
                // something reported a minute ago reads as a broken counter.
                Text(L10n.issuesAgeDays(issue.ageDays))
                    .font(.caption)
                    .foregroundStyle(issue.isStale ? Palette.warningText : Palette.textSecondary)
                    .monospacedDigit()
            }

            if issue.affectedCount > 1 {
                Label {
                    Text(issue.affectedCount, format: .number)
                } icon: {
                    Image(systemName: "hand.raised.fill")
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(isAffected ? Palette.warningText : Palette.textSecondary)
                .contentTransition(.numericText(value: Double(issue.affectedCount)))
            }
        }
    }

    private struct RowBadge {
        let id: String
        let symbol: String
        let text: String
        let tint: Color
    }

    /// The rollups the server computed, and only the ones that are asking for
    /// something. A row that always carries three badges is a row where none of
    /// them means anything.
    private var badges: [RowBadge] {
        var out: [RowBadge] = []
        if issue.partsOpen > 0 {
            out.append(RowBadge(
                id: "parts",
                symbol: "cart.fill",
                text: String(localized: L10n.issuesPartsPending(issue.partsOpen)),
                tint: Palette.statShopping
            ))
        }
        if issue.spent > 0, let currency = issue.spentCurrency {
            out.append(RowBadge(
                id: "spent",
                symbol: "creditcard.fill",
                text: Money.compactText(issue.spent, currency: currency),
                // The same indigo the cost row on the detail screen uses, so a
                // figure means the same thing in both places.
                tint: Palette.indigo
            ))
        }
        if issue.taskID != nil {
            out.append(RowBadge(
                id: "chore",
                symbol: "checklist",
                text: String(localized: L10n.issuesHasChore),
                tint: Palette.textSecondary
            ))
        }
        if issue.eventID != nil {
            out.append(RowBadge(
                id: "visit",
                symbol: "calendar",
                text: String(localized: L10n.issuesHasVisit),
                tint: Palette.statEvents
            ))
        }
        return out
    }
}

/// The row's surface: a place's shared sheet, or the glass card without the
/// lean (the finger on this row belongs to the swipe).
private struct IssueRowSurface: ViewModifier {
    let position: PaperRowPosition?
    let tone: PaperTone

    @ViewBuilder
    func body(content: Content) -> some View {
        if let position {
            content.sheetRow(position, tone: tone)
        } else {
            content.glassRow(interactive: false)
        }
    }
}

/// One settled problem, on the History face.
///
/// The resolution is the whole point of the row: "what fixed it last time" is
/// the single most useful sentence in this module when the same thing goes
/// again, and a history that only recorded *that* it was fixed would throw it
/// away.
private struct SettledRow: View {
    let issue: HouseIssue
    let resolvedByName: String
    let glass: Namespace.ID
    let onTap: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: issue.status.symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(issue.status.tint)
                .frame(width: 34, height: 34)
                .background(issue.status.tint.opacity(0.16), in: .circle)

            VStack(alignment: .leading, spacing: 3) {
                Text(issue.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)

                HStack(spacing: 4) {
                    Image(systemName: issue.area.symbol).font(.system(size: 9))
                    Text(issue.area.title)
                    if let resolved = issue.resolvedAt {
                        Text(verbatim: "·")
                        Text(resolved.date, format: .dateTime.day().month(.abbreviated).year())
                    }
                    Text(verbatim: "·")
                    Text(resolvedByName).lineLimit(1)
                }
                .font(.caption)
                .foregroundStyle(.secondaryText)

                if let resolution = issue.resolution, !resolution.isEmpty {
                    Text(resolution)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                        .lineLimit(2)
                        .padding(.top, 2)
                }
            }

            Spacer(minLength: 4)

            if issue.spent > 0, let currency = issue.spentCurrency {
                Text(Money.compactText(issue.spent, currency: currency))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondaryText)
            }
        }
        .glassRow()
        .contentShape(.rect)
        .glassEffectID(issue.id.rawValue, in: glass)
        .onTapGesture(perform: onTap)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, onTap)
    }
}
