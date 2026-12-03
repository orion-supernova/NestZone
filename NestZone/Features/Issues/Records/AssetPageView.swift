import ComposableArchitecture
import PhotosUI
import SwiftUI

/// One appliance, pushed on the stack that asked for it.
struct AssetPageView: View {
    @Bindable var store: StoreOf<AssetPageFeature>

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let moderation = ModerationDirectory.shared
    @Shared(.pro) private var pro
    @State private var picked: [PhotosPickerItem] = []
    @State private var showsPicker = false
    @Namespace private var glass

    var body: some View {
        Group {
            if let detail = store.detail {
                content(detail)
            } else if store.isGone {
                EmptyStateView(
                    title: L10n.recAssetGoneTitle,
                    message: L10n.recAssetGoneMessage,
                    symbol: "washer"
                )
                .frame(maxHeight: .infinity)
            } else {
                LoadingView()
            }
        }
        .background(Backdrop(tint: theme.accent))
        .navigationTitle(Text(store.asset?.name ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if store.asset != nil {
                ToolbarItem(placement: .primaryAction) { overflowMenu }
            }
        }
        .task { await store.send(.task).finish() }
        .photosPicker(
            isPresented: $showsPicker,
            selection: $picked,
            maxSelectionCount: max(1, store.photoRoom),
            matching: .images
        )
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task {
                var loaded: [Data] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self) { loaded.append(data) }
                }
                store.send(.photosPicked(loaded))
            }
        }
        .sheet(item: $store.manual) { page in
            SafariView(url: page.url).ignoresSafeArea()
        }
        .alert($store.scope(state: \.alert, action: \.alert))
        .confirmationDialog($store.scope(state: \.confirm, action: \.confirm))
        .hostedSheet(item: $store.scope(state: \.edit, action: \.edit)) { store in
            AssetComposerSheet(store: store)
        }
        .hostedSheet(item: $store.scope(state: \.jobComposer, action: \.jobComposer)) { store in
            MaintenanceComposerSheet(store: store)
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
    }

    private func content(_ detail: AssetDetail) -> some View {
        let asset = detail.asset
        return ScrollView {
            LazyVStack(spacing: Metrics.sectionSpacing) {
                hero(asset).appear(0)
                headline(asset).appear(1)
                if !facts(asset).isEmpty { factsCard(asset).appear(2) }
                if let notes = asset.notes, !notes.isEmpty {
                    GlassCard { Text(notes).font(.subheadline) }
                        .padding(.horizontal, Metrics.screenPadding)
                        .appear(3)
                }
                repairsSection(detail).appear(4)
                jobsSection(detail).appear(5)
            }
            .padding(.bottom, Metrics.scrollBottomInset)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

    // MARK: - Hero

    @ViewBuilder
    private func hero(_ asset: AssetDocument) -> some View {
        // A picture this person reported is not drawn for them again.
        let visible = asset.photos.filter { !moderation.isPhotoHidden($0.id) }
        let photos = visible.map(\.ref)
        let mine = Set(visible.filter { $0.uploader != nil && $0.uploader == store.currentUserID }.map(\.id))
        if photos.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: asset.kind.symbol)
                    .font(.system(size: 44, weight: .medium))
                    .foregroundStyle(.accentText)
                    .accessibilityHidden(true)
                Button { addPhotosTapped() } label: {
                    Label { Text(L10n.recAssetAddPhotos) } icon: { Image(systemName: "camera.fill") }
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.glass)
                .proLocked(.issues)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 170)
            .glassCard(tinted: theme.accent.opacity(0.1))
            .padding(.horizontal, Metrics.screenPadding)
        } else {
            IssuePhotoStrip(
                photos: photos,
                onDelete: { store.send(.removePhotoTapped($0)) },
                onReport: { store.send(.reportPhotoTapped($0)) },
                canReport: { !mine.contains($0) }
            )
            .padding(.horizontal, Metrics.screenPadding)
            .overlay(alignment: .topTrailing) {
                if store.uploading > 0 {
                    ProgressView().padding(10).glassEffect(.regular, in: .capsule)
                        .padding(.trailing, Metrics.screenPadding + 8).padding(.top, 8)
                }
            }
        }
    }

    // MARK: - Headline and warranty

    private func headline(_ asset: AssetDocument) -> some View {
        let status = WarrantyStatus(until: asset.warrantyUntil)
        return GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Badge(String(localized: asset.kind.title), tint: theme.accent, symbol: asset.kind.symbol)
                    WarrantyChip(until: asset.warrantyUntil)
                }
                Text(asset.name).font(.title2.weight(.semibold))
                if let make = makeAndModel(asset) {
                    Text(make).font(.subheadline).foregroundStyle(.secondaryText)
                }
                if let until = asset.warrantyUntil {
                    Label {
                        Text(status == .expired
                            ? L10n.recWarrantyEndedOn(until.date.formatted(.dateTime.day().month(.wide).year()))
                            : L10n.recWarrantyUntil(until.date.formatted(.dateTime.day().month(.wide).year())))
                    } icon: {
                        Image(systemName: status.symbol).foregroundStyle(status.tint)
                    }
                    .font(.footnote)
                }
                if let manual = asset.manualLink {
                    Button { store.send(.manualTapped) } label: {
                        Label { Text(L10n.recAssetManual) } icon: { Image(systemName: "book.fill") }
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .buttonStyle(.glass)
                    .accessibilityHint(Text(manual.host() ?? ""))
                }
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
    }

    private func makeAndModel(_ asset: AssetDocument) -> String? {
        let parts = [asset.brand, asset.model].compactMap { $0?.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    // MARK: - Facts

    private struct Fact: Identifiable {
        let id: Int
        let title: LocalizedStringResource
        let value: String
    }

    /// The facts that were filled in, in the order they are asked.
    private func facts(_ asset: AssetDocument) -> [Fact] {
        var rows: [(LocalizedStringResource, String?)] = [
            (L10n.recFactRoom, asset.room),
            (L10n.recFactBrand, asset.brand),
            (L10n.recFactModel, asset.model),
            (L10n.recFactSerial, asset.serial),
            (L10n.recFactBought, asset.boughtAt.map { $0.date.formatted(.dateTime.day().month(.abbreviated).year()) }),
        ]
        if let price = asset.price, price > 0 {
            rows.append((L10n.recFactPrice, Money.text(price, currency: asset.currency ?? Money.deviceDefault)))
        }
        return rows.enumerated().compactMap { index, row in
            guard let value = row.1?.trimmingCharacters(in: .whitespaces), !value.isEmpty else { return nil }
            return Fact(id: index, title: row.0, value: value)
        }
    }

    private func factsCard(_ asset: AssetDocument) -> some View {
        GlassCard {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                ForEach(facts(asset)) { fact in
                    GridRow {
                        Text(fact.title).font(.footnote).foregroundStyle(.secondaryText)
                        Text(fact.value).font(.subheadline).textSelection(.enabled)
                            .gridColumnAlignment(.leading)
                    }
                }
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
    }

    // MARK: - History

    private func repairsSection(_ detail: AssetDetail) -> some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(L10n.recRepairsTitle, subtitle: L10n.recRepairsSubtitle, symbol: "wrench.and.screwdriver")
            if !detail.spent.isEmpty {
                // One total per currency: adding lira to euros is not a number.
                FlowLayout(spacing: 8, lineSpacing: 6) {
                    ForEach(detail.spent) { total in
                        Badge(
                            String(localized: L10n.recSpentTotal(Money.text(total.amount, currency: total.currency))),
                            tint: Palette.indigo,
                            symbol: "creditcard.fill"
                        )
                    }
                }
            }
            if detail.repairs.isEmpty {
                Text(L10n.recRepairsEmpty)
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                GlassList {
                    ForEach(detail.repairs) { repair in
                        Button { store.send(.repairTapped(repair.id)) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: repair.status.symbol)
                                    .font(.subheadline)
                                    .foregroundStyle(repair.status.tint)
                                    .frame(width: 30)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(repair.title).font(.subheadline.weight(.medium)).lineLimit(2)
                                    HStack(spacing: 4) {
                                        Text(repair.status.title)
                                        Text(verbatim: "·")
                                        Text(repair.created.date, format: .dateTime.day().month(.abbreviated).year())
                                    }
                                    .font(.caption)
                                    .foregroundStyle(.secondaryText)
                                    if let fix = repair.resolution, !fix.isEmpty {
                                        Text(fix).font(.caption).foregroundStyle(.secondaryText).lineLimit(2)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                if let first = repair.spent.first {
                                    Text(Money.text(first.amount, currency: first.currency))
                                        .font(.caption.weight(.semibold))
                                        .monospacedDigit()
                                }
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .glassRow()
                        .glassEffectID(repair.id.rawValue, in: glass)
                    }
                }
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
    }

    private func jobsSection(_ detail: AssetDetail) -> some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(L10n.recMaintenanceTitle, symbol: "calendar.badge.clock") {
                Button { store.send(.addJobTapped) } label: {
                    Image(systemName: "plus")
                        .font(.footnote.weight(.bold))
                        .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.accentText)
                .accessibilityLabel(Text(L10n.recJobNewTitle))
                .proLocked(.issues, placement: .inset)
            }
            if detail.maintenance.isEmpty {
                Text(L10n.recAssetNoJobs)
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                GlassList {
                    ForEach(detail.maintenance) { job in
                        Button { store.send(.jobTapped(job.id)) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(job.title).font(.subheadline.weight(.medium))
                                    Text(job.every.summary).font(.caption).foregroundStyle(.secondaryText)
                                }
                                Spacer(minLength: 8)
                                Text(job.nextDue.date, format: .dateTime.day().month(.abbreviated))
                                    .font(.caption.weight(.semibold))
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .glassRow()
                        .glassEffectID(job.id.rawValue, in: glass)
                    }
                }
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
    }

    /// The picker for a Plus house, the paywall for one without.
    private func addPhotosTapped() {
        if pro.isPro { showsPicker = true } else { store.send(.lockedTapped) }
    }

    // MARK: - Overflow

    private var overflowMenu: some View {
        Menu {
            Button { store.send(.editTapped) } label: {
                Label { Text(L10n.commonEdit) } icon: { Image(systemName: "pencil") }
            }
            if store.photoRoom > 0 {
                Button { addPhotosTapped() } label: {
                    Label { Text(L10n.recAssetAddPhotos) } icon: { Image(systemName: "camera") }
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
