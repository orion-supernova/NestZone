import ComposableArchitecture
import SwiftUI

/// The Home face of Problems: appliances as cards with a photo and a warranty
/// chip, the next jobs grouped by when they fall due, and the book of people
/// the house calls.
///
/// Three sections on one page rather than a second switch under the first: two
/// switches stacked at the top of a screen read as one control with a second
/// row, which is the reason `InnerSwitch` is the only one.
struct HomeRecordsView: View {
    @Bindable var store: StoreOf<HomeRecordsFeature>

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var glass

    var body: some View {
        VStack(spacing: Metrics.sectionSpacing) {
            if !store.hasLoaded {
                skeleton
            } else {
                assetsSection.appear(0)
                maintenanceSection.appear(1)
                contactsSection.appear(2)
                if !store.shares.isEmpty { sharesSection.appear(3) }
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
        .task { await store.send(.task).finish() }
        .alert($store.scope(state: \.alert, action: \.alert))
        .hostedSheet(item: $store.scope(state: \.assetComposer, action: \.assetComposer)) { store in
            AssetComposerSheet(store: store)
        }
        .hostedSheet(item: $store.scope(state: \.jobComposer, action: \.jobComposer)) { store in
            MaintenanceComposerSheet(store: store)
        }
        .hostedSheet(item: $store.scope(state: \.contactComposer, action: \.contactComposer)) { store in
            ContactComposerSheet(store: store)
        }
        .hostedSheet(item: $store.openContact) { open in
            ContactCardSheet(
                contact: store.contacts[id: open.id],
                onEdit: { store.send(.editContactTapped(open.id)) },
                onDelete: { store.send(.deleteContactTapped(open.id)) }
            )
            .presentationDetents([.medium, .large])
        }
    }

    private var skeleton: some View {
        SkeletonList(rows: 5, height: 72).redacted(reason: .placeholder)
    }

    // MARK: - Appliances

    private var assetsSection: some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(L10n.recAssetsTitle, subtitle: L10n.recAssetsSubtitle, symbol: "washer") {
                addButton(L10n.recAssetNewTitle) { store.send(.addAssetTapped) }
            }
            if store.assets.isEmpty {
                emptyCard(
                    symbol: "washer",
                    title: L10n.recAssetsEmptyTitle,
                    message: L10n.recAssetsEmptyMessage,
                    action: L10n.recAssetsEmptyAction
                ) { store.send(.addAssetTapped) }
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 150), spacing: Metrics.stackSpacing)],
                    spacing: Metrics.stackSpacing
                ) {
                    ForEach(store.assets) { asset in
                        AssetCard(asset: asset) { store.send(.assetTapped(asset.id)) }
                    }
                }
            }
        }
    }

    // MARK: - Maintenance

    private var maintenanceSection: some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(L10n.recMaintenanceTitle, subtitle: L10n.recMaintenanceSubtitle, symbol: "calendar.badge.clock") {
                addButton(L10n.recJobNewTitle) { store.send(.addJobTapped) }
            }
            if store.jobs.isEmpty {
                emptyCard(
                    symbol: "wrench.and.screwdriver",
                    title: L10n.recMaintenanceEmptyTitle,
                    message: L10n.recMaintenanceEmptyMessage,
                    action: L10n.recMaintenanceEmptyAction
                ) { store.send(.addJobTapped) }
            } else {
                let names = store.names
                ForEach(store.jobBands) { band in
                    jobBand(band, names: names)
                }
            }
        }
        .animation(reduceMotion ? Motion.fade : Motion.spring, value: store.jobs)
    }

    private func jobBand(_ band: HomeRecordsFeature.State.JobBand, names: [UserID: String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(band.bucket.title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(band.bucket == .overdue ? Palette.dangerText : Palette.textSecondary)
                .textCase(.uppercase)
                .accessibilityAddTraits(.isHeader)
            GlassList {
                ForEach(band.jobs) { job in
                    jobRow(job, names: names)
                }
            }
        }
    }

    private func jobRow(_ job: MaintenanceJob, names: [UserID: String]) -> some View {
        let name: String? = job.assignee.flatMap { names[$0] }
        return JobRow(
            job: job,
            isTicked: store.ticked[job.id] != nil,
            assigneeName: name,
            glass: glass,
            onOpen: { store.send(.jobTapped(job.id)) },
            onDone: { store.send(.markDoneTapped(job.id)) }
        )
    }

    // MARK: - Contacts

    private var contactsSection: some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(L10n.recContactsTitle, subtitle: L10n.recContactsSubtitle, symbol: "person.crop.rectangle.stack") {
                addButton(L10n.recContactNewTitle) { store.send(.addContactTapped) }
            }
            if store.contacts.isEmpty {
                emptyCard(
                    symbol: "phone.badge.plus",
                    title: L10n.recContactsEmptyTitle,
                    message: L10n.recContactsEmptyMessage,
                    action: L10n.recContactsEmptyAction
                ) { store.send(.addContactTapped) }
            } else {
                GlassList {
                    ForEach(store.contacts) { contact in
                        ContactRow(contact: contact, glass: glass) {
                            store.send(.contactTapped(contact.id))
                        }
                    }
                }
            }
        }
    }

    // MARK: - Shared links

    private var sharesSection: some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(L10n.recSharesTitle, subtitle: L10n.recSharesSubtitle, symbol: "link")
            GlassList {
                ForEach(store.shares) { share in
                    ShareRow(share: share, glass: glass) { store.send(.revokeShareTapped(share.id)) }
                }
            }
        }
    }

    // MARK: - Pieces

    private func addButton(_ label: LocalizedStringResource, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.footnote.weight(.bold))
                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.accentText)
        .accessibilityLabel(Text(label))
        .proLocked(.issues, placement: .inset)
    }

    private func emptyCard(
        symbol: String,
        title: LocalizedStringResource,
        message: LocalizedStringResource,
        action: LocalizedStringResource,
        onTap: @escaping () -> Void
    ) -> some View {
        GlassCard {
            VStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(.accentText)
                    .accessibilityHidden(true)
                Text(title).font(.subheadline.weight(.semibold))
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .multilineTextAlignment(.center)
                Button(action: onTap) { Text(action).font(.subheadline.weight(.semibold)) }
                    .buttonStyle(.glass)
                    .proLocked(.issues)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

extension MaintenanceJob.Bucket {
    var title: LocalizedStringResource {
        switch self {
        case .overdue: L10n.recBucketOverdue
        case .thisWeek: L10n.recBucketThisWeek
        case .later: L10n.recBucketLater
        }
    }
}

// MARK: - Rows

/// One appliance: its picture (or its kind's glyph), what it is and where, and
/// the warranty as a capsule.
private struct AssetCard: View {
    let asset: HomeAsset
    let onTap: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 0) {
                photo
                    .frame(height: 104)
                    .frame(maxWidth: .infinity)
                    .clipped()
                VStack(alignment: .leading, spacing: 4) {
                    Text(asset.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let line = subtitle {
                        Text(line)
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                            .lineLimit(1)
                    }
                    WarrantyChip(until: asset.warrantyUntil)
                        .padding(.top, 2)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .clipShape(.rect(cornerRadius: Metrics.cardRadius, style: .continuous))
            .glassCard()
            .contentShape(.rect(cornerRadius: Metrics.cardRadius, style: .continuous))
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String? {
        let parts = [asset.room, asset.makeAndModel]
            .compactMap { $0?.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var photo: some View {
        if let thumb = asset.thumbURL, let url = URL(string: thumb) {
            RemoteImage(
                url: url,
                targetSize: CGSize(width: 180, height: 104),
                persistence: .disk
            ) { Color.clear }
        } else {
            ZStack {
                theme.accent.opacity(0.12)
                Image(systemName: asset.kind.symbol)
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(.accentText)
            }
            .accessibilityHidden(true)
        }
    }
}

/// One job: a tick, what it is and how often, and when it falls due.
///
/// The tick is a button on the row rather than a swipe: a swipe inside a
/// scrolling stack competes with the scroll for the same touch, and a job
/// marked done by a finger that was only trying to scroll is a service that
/// never happened. It writes at once and the row says so; the live read brings
/// the next date, and a refused write puts the row back.
private struct JobRow: View {
    let job: MaintenanceJob
    let isTicked: Bool
    let assigneeName: String?
    let glass: Namespace.ID
    let onOpen: () -> Void
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// This person's taps, for the haptic: never a value a push can change.
    @State private var taps = 0

    var body: some View {
        HStack(spacing: 12) {
            tick

            Button(action: onOpen) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(job.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .strikethrough(isTicked)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        HStack(spacing: 4) {
                            Text(job.every.summary)
                            if let asset = job.assetName {
                                Text(verbatim: "·")
                                Text(asset).lineLimit(1)
                            }
                            if let assigneeName {
                                Text(verbatim: "·")
                                Text(assigneeName).lineLimit(1)
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                    }
                    Spacer(minLength: 4)
                    due
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .glassRow()
        .glassEffectID(job.id.rawValue, in: glass)
        .accessibilityElement(children: .contain)
        .contextMenu {
            Button(action: markDone) {
                Label { Text(L10n.recJobDone) } icon: { Image(systemName: "checkmark.circle") }
            }
        }
        .sensoryFeedback(.success, trigger: taps)
    }

    private func markDone() {
        guard !isTicked else { return }
        taps += 1
        onDone()
    }

    private var tick: some View {
        Button(action: markDone) {
            Image(systemName: isTicked ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(isTicked ? Palette.success : Palette.accessory)
                .symbolEffect(.bounce, options: reduceMotion ? .nonRepeating.speed(0) : .nonRepeating, value: isTicked)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L10n.recJobDone))
        .accessibilityValue(Text(job.title))
        .disabled(isTicked)
        .proLocked(.issues, placement: .inset)
    }

    private var due: some View {
        let days = job.daysUntilDue()
        return VStack(alignment: .trailing, spacing: 2) {
            if isTicked {
                Text(L10n.recJobDoneNow).font(.caption.weight(.semibold)).foregroundStyle(Palette.successText)
            } else {
                Text(job.nextDue.date, format: .dateTime.day().month(.abbreviated))
                    .font(.caption.weight(.semibold))
                if days < 0 {
                    Text(L10n.recDaysLate(-days))
                        .font(.caption2)
                        .foregroundStyle(Palette.dangerText)
                } else if days == 0 {
                    Text(L10n.recDueToday).font(.caption2).foregroundStyle(Palette.warningText)
                }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

/// One person in the book.
private struct ContactRow: View {
    let contact: HomeContact
    let glass: Namespace.ID
    let onTap: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onTap) {
                HStack(spacing: 12) {
                    Image(systemName: contact.role.symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.accentText)
                        .frame(width: 38, height: 38)
                        .background(theme.accent.opacity(0.14), in: .circle)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(contact.name)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            Text(contact.role.title)
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                            if contact.rating != nil { StarRating(rating: contact.rating) }
                        }
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if let call = contact.callURL {
                Button { openURL(call) } label: {
                    Image(systemName: "phone.fill")
                        .font(.subheadline)
                        .foregroundStyle(Palette.success)
                        .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L10n.recCall(contact.name)))
            }
        }
        .glassRow()
        .glassEffectID(contact.id.rawValue, in: glass)
    }
}

/// A landlord link still working, and the way to end it.
private struct ShareRow: View {
    let share: IssueShare
    let glass: Namespace.ID
    let onRevoke: () -> Void

    @State private var isConfirming = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "link")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.accentText)
                .frame(width: 38, height: 38)
                .background(Palette.accessory.opacity(0.15), in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(share.issues.map(\.title).joined(separator: ", "))
                    .font(.subheadline.weight(.medium))
                    .lineLimit(2)
                HStack(spacing: 4) {
                    Text(L10n.recShareUntil)
                    Text(share.expiresAt.date, format: .dateTime.day().month(.abbreviated))
                    if share.includesCosts {
                        Text(verbatim: "·")
                        Text(L10n.recShareWithCosts)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondaryText)
            }
            Spacer(minLength: 4)
            Button { isConfirming = true } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Palette.accessory)
                    .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L10n.recShareRevoke))
        }
        .glassRow()
        .glassEffectID(share.id.rawValue, in: glass)
        .confirmationDialog(
            Text(L10n.recShareRevokeTitle),
            isPresented: $isConfirming,
            titleVisibility: .visible
        ) {
            Button(role: .destructive, action: onRevoke) { Text(L10n.recShareRevoke) }
            Button(role: .cancel) {} label: { Text(L10n.commonCancel) }
        } message: {
            Text(L10n.recShareRevokeMessage)
        }
    }
}

// MARK: - The contact's card

/// Somebody in the book, with the three ways to reach them one tap away.
struct ContactCardSheet: View {
    let contact: HomeContact?
    let onEdit: () -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.theme) private var theme
    /// Asked here, over the card: a dialog attached beneath a sheet never shows.
    @State private var isConfirmingDelete = false

    var body: some View {
        NavigationStack {
            Group {
                if let contact {
                    ScrollView {
                        VStack(spacing: Metrics.sectionSpacing) {
                            header(contact)
                            reach(contact)
                            if let notes = contact.notes, !notes.isEmpty {
                                GlassCard {
                                    Text(notes).font(.subheadline)
                                }
                            }
                            HStack(spacing: 10) {
                                Button(action: onEdit) {
                                    Label { Text(L10n.commonEdit) } icon: { Image(systemName: "pencil") }
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.glass)
                                .proLocked(.issues)
                                Button(role: .destructive) { isConfirmingDelete = true } label: {
                                    Label { Text(L10n.commonDelete) } icon: { Image(systemName: "trash") }
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.glass)
                            }
                        }
                        .padding(Metrics.screenPadding)
                    }
                } else {
                    // Deleted from another phone while open.
                    Color.clear.onAppear { dismiss() }
                }
            }
            .background(Backdrop(tint: theme.accent))
            .navigationTitle(Text(contact?.name ?? ""))
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog(
                Text(L10n.recContactDeleteTitle(contact?.name ?? "")),
                isPresented: $isConfirmingDelete,
                titleVisibility: .visible
            ) {
                Button(role: .destructive, action: onDelete) { Text(L10n.commonDelete) }
                Button(role: .cancel) {} label: { Text(L10n.commonCancel) }
            } message: {
                Text(L10n.recContactDeleteMessage)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text(L10n.commonDone) }
                }
            }
        }
    }

    private func header(_ contact: HomeContact) -> some View {
        VStack(spacing: 8) {
            Image(systemName: contact.role.symbol)
                .font(.title)
                .foregroundStyle(.accentText)
                .frame(width: 72, height: 72)
                .background(theme.accent.opacity(0.14), in: .circle)
                .accessibilityHidden(true)
            Text(contact.role.title)
                .font(.subheadline)
                .foregroundStyle(.secondaryText)
            if contact.rating != nil { StarRating(rating: contact.rating) }
        }
        .frame(maxWidth: .infinity)
    }

    private func reach(_ contact: HomeContact) -> some View {
        HStack(spacing: 10) {
            reachButton(L10n.recReachCall, "phone.fill", contact.callURL)
            reachButton(L10n.recReachMessage, "message.fill", contact.messageURL)
            reachButton(L10n.recReachEmail, "envelope.fill", contact.mailURL)
        }
    }

    private func reachButton(_ title: LocalizedStringResource, _ symbol: String, _ url: URL?) -> some View {
        Button {
            if let url { openURL(url) }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.title3)
                Text(title).font(.caption.weight(.medium))
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .contentShape(.rect)
        }
        .buttonStyle(.glass)
        .disabled(url == nil)
    }
}
