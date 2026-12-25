import ComposableArchitecture
import PhotosUI
import SwiftUI

/// What the expense composer adds in Money's later waves, as cards under the
/// split: saved splits, several payers, receipt photos and a scan, the
/// receipt's lines, split by who was home, a shopping trip, and repeating.
/// Everything here is optional; a plain expense never looks at it.
struct ExpenseExtrasView: View {
    @Bindable var store: StoreOf<ExpenseComposerFeature>

    @Dependency(\.paywall) private var paywall
    @Shared(.pro) private var pro: ProStatus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picked: [PhotosPickerItem] = []
    @State private var scanning = false

    var body: some View {
        VStack(spacing: Metrics.sectionSpacing) {
            if !store.presets.isEmpty { presetsCard }
            receiptsCard
            if !store.items.isEmpty { itemsCard }
            payersCard
            presenceCard
            if !store.tripOffer.isEmpty { tripCard }
            repeatCard
        }
        .fullScreenCover(isPresented: $scanning) {
            ReceiptCamera { images in
                scanning = false
                Task { await handleScan(images) }
            } onCancel: { scanning = false }
            .ignoresSafeArea()
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            Task {
                var datas: [Data] = []
                for item in items { if let data = try? await item.loadTransferable(type: Data.self) { datas.append(data) } }
                picked = []
                store.send(.receiptsPicked(datas))
            }
        }
    }

    private func handleScan(_ images: [UIImage]) async {
        let rows = await ReceiptReader.read(images)
        store.send(.scanned(ReceiptParser.parse(rows: rows)))
        // The photos of the receipt ride along as its attachments.
        let shots = await Task.detached { images.compactMap { ReceiptPhotoEncoding.encode($0) } }.value
        store.send(.receiptEncoded(shots))
    }

    // MARK: Cards

    private var presetsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(L10n.mpPresetsTitle, symbol: "person.2.crop.square.stack")
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(store.presets) { preset in
                            Chip(preset.name) { store.send(.presetApplied(preset)) }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private var receiptsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(L10n.mpReceipts, symbol: "receipt")
                // The photos picked so far, then any documents, then the ways
                // to add: a photo, a scan that also reads the lines, a file.
                MoneyFilesStrip(
                    store: store.scope(state: \.documents, action: \.documents),
                    sources: [.files],
                    tile: CGSize(width: 72, height: 96)
                ) {
                    ForEach(Array(store.receiptShots.enumerated()), id: \.offset) { index, shot in
                        ZStack(alignment: .topTrailing) {
                            if let image = UIImage(data: shot.thumbnail.data) {
                                Image(uiImage: image).resizable().scaledToFill()
                                    .frame(width: 72, height: 96).clipShape(.rect(cornerRadius: 10, style: .continuous))
                            }
                            Button { store.send(.receiptRemoved(index)) } label: {
                                Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, .black.opacity(0.55))
                                    .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                            }
                            .accessibilityLabel(Text(L10n.commonDelete))
                        }
                    }
                    if store.isEncoding { ProgressView().frame(width: 72, height: 96) }
                } trailing: {
                    PhotosPicker(selection: $picked, maxSelectionCount: 4, matching: .images) {
                        ReceiptTile(symbol: "photo.badge.plus", title: L10n.mpAddReceipt)
                    }
                    .buttonStyle(.pressable)
                    if ReceiptCamera.isAvailable {
                        Button { gatePlus { scanning = true } } label: { ReceiptTile(symbol: "doc.viewfinder", title: L10n.mpScan) }
                            .buttonStyle(.pressable)
                    }
                }
            }
        }
    }

    private var itemsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(L10n.mpSplitByLines, subtitle: L10n.mpSplitByLinesHint, symbol: "list.bullet.rectangle")
                ForEach(Array(store.items.enumerated()), id: \.offset) { index, item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(item.name.isEmpty ? String(localized: L10n.mpLineUnnamed) : item.name)
                                .font(.subheadline).lineLimit(1)
                            Spacer()
                            Text(Money.text(item.amount, currency: store.currency))
                                .font(.subheadline.weight(.medium)).monospacedDigit()
                                .foregroundStyle(item.amount < 0 ? Palette.successText : Color.primary)
                            Button { store.send(.itemRemoved(index)) } label: {
                                Image(systemName: "minus.circle").foregroundStyle(.secondaryText)
                                    .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                            }
                            .accessibilityLabel(Text(L10n.commonDelete))
                        }
                        HStack(spacing: 8) {
                            ForEach(store.orderedMembers) { member in
                                let on = item.assignedTo.contains(member.id)
                                Button { store.send(.itemToggled(index, member.id)) } label: {
                                    Avatar(user: member, size: 30, viewable: false)
                                        .opacity(on ? 1 : 0.35)
                                        .overlay(alignment: .bottomTrailing) {
                                            if on { Image(systemName: "checkmark.circle.fill").font(.caption2).foregroundStyle(.white, Color.accentColor) }
                                        }
                                        .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
                                        .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text(member.displayName))
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                    }
                }
                Text(L10n.mpLinesRest).font(.caption).foregroundStyle(.secondaryText)
            }
        }
    }

    private var payersCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: Binding(
                    get: { store.multiPayers },
                    set: { on in gatePlus { store.send(.binding(.set(\.multiPayers, on))) } }
                )) {
                    HStack { SectionHeader(L10n.mpSeveralPayers, symbol: "person.2.wave.2"); PlusMark(isLocked: !pro.isPro) }
                }
                if store.multiPayers {
                    ForEach(store.orderedMembers) { member in
                        HStack {
                            Avatar(user: member, size: 28, viewable: false)
                            Text(member.displayName).font(.subheadline)
                            Spacer()
                            if member.id == store.paidBy {
                                Text(Money.text(max(store.payerRemainder, 0), currency: store.currency))
                                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                                    .foregroundStyle(store.payerRemainder < 0 ? Palette.dangerText : Color.primary)
                            } else {
                                TextField("0", text: Binding(
                                    get: { store.payerText[member.id] ?? "" },
                                    set: { store.payerText[member.id] = $0 }
                                ))
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                .frame(width: 100).monospacedDigit()
                            }
                        }
                    }
                    Text(L10n.mpPayersHint).font(.caption).foregroundStyle(.secondaryText)
                }
            }
        }
    }

    private var presenceCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: Binding(
                    get: { store.presenceOn },
                    set: { on in gatePlus { store.send(.binding(.set(\.presenceOn, on))) } }
                )) {
                    HStack { SectionHeader(L10n.mpSplitByHome, symbol: "house"); PlusMark(isLocked: !pro.isPro) }
                }
                if store.presenceOn {
                    DatePicker(String(localized: L10n.mpExportFrom), selection: $store.presenceFrom, in: ...store.presenceTo, displayedComponents: .date)
                    DatePicker(String(localized: L10n.mpExportTo), selection: $store.presenceTo, in: store.presenceFrom..., displayedComponents: .date)
                    Text(L10n.mpSplitByHomeHint).font(.caption).foregroundStyle(.secondaryText)
                }
            }
        }
    }

    private var tripCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack { SectionHeader(L10n.mpFromTrip, symbol: "cart"); PlusMark(isLocked: !pro.isPro) }
                ForEach(store.tripOffer) { item in
                    Button { gatePlus { store.send(.tripToggled(item.id)) } } label: {
                        HStack {
                            Image(systemName: store.tripItems.contains(item.id) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(store.tripItems.contains(item.id) ? Color.accentColor : .secondary)
                            Text(item.name).foregroundStyle(.primary)
                            Spacer()
                        }
                        .frame(minHeight: Metrics.minTapTarget).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(store.tripItems.contains(item.id) ? .isSelected : [])
                }
            }
        }
    }

    private var repeatCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack { SectionHeader(L10n.mpRepeat, symbol: "arrow.triangle.2.circlepath"); PlusMark(isLocked: !pro.isPro) }
                FlowLayout(spacing: 8) {
                    Chip(String(localized: L10n.mpNever), isSelected: store.repeatCycle == nil) { store.repeatCycle = nil }
                    ForEach(RecurrenceCycle.allCases) { cycle in
                        Chip(String(localized: cycle.title), isSelected: store.repeatCycle == cycle) {
                            gatePlus { store.repeatCycle = cycle }
                        }
                    }
                }
            }
        }
    }

    /// Plus parts ask for Plus at the tap; the paywall answers and nothing changes.
    private func gatePlus(_ action: () -> Void) {
        if pro.isPro { action() } else { paywall.request(.finance) }
    }
}

private struct ReceiptTile: View {
    let symbol: String
    let title: LocalizedStringResource

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.title3.weight(.semibold))
            Text(title).font(.caption.weight(.medium)).multilineTextAlignment(.center)
        }
        .foregroundStyle(.accentText)
        .frame(width: 84, height: 96)
        .background(.quaternary, in: .rect(cornerRadius: 12, style: .continuous))
    }
}
