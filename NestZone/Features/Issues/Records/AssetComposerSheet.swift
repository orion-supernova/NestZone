import ComposableArchitecture
import SwiftUI

/// Adding an appliance or editing one.
struct AssetComposerSheet: View {
    @Bindable var store: StoreOf<AssetComposerFeature>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var isPickingCurrency = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.sectionSpacing) {
                    nameCard.appear(0)
                    kindPicker.appear(1)
                    if !store.isEditing { photosCard.appear(2) }
                    moreCard.appear(3)
                    if let error = store.inlineError { RecordInlineError(message: error) }
                }
                .padding(Metrics.screenPadding)
                .shake(on: store.shakes)
            }
            .background(Backdrop(tint: theme.accent))
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(Text(store.isEditing ? L10n.recAssetEditTitle : L10n.recAssetNewTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                RecordSheetToolbar(
                    isSubmitting: store.isSubmitting,
                    canSubmit: store.canSubmit,
                    title: store.isEditing ? L10n.commonSave : L10n.recAdd,
                    onSubmit: { store.send(.submitTapped) },
                    onCancel: { dismiss() }
                )
            }
            .animation(Motion.spring, value: store.showsMore)
            .animation(Motion.fade, value: store.inlineError)
        }
    }

    private var nameCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                TextField(text: $store.fields.name) { Text(L10n.recAssetNamePlaceholder) }
                    .font(.body.weight(.medium))
                    .textInputAutocapitalization(.sentences)
                Divider().opacity(0.4)
                TextField(text: $store.fields.room) { Text(L10n.recAssetRoomPlaceholder) }
                    .font(.subheadline)
                    .textInputAutocapitalization(.words)
            }
        }
    }

    private var kindPicker: some View {
        FlowLayout(spacing: 8, lineSpacing: 8) {
            ForEach(AssetKind.allCases) { kind in
                Chip(
                    String(localized: kind.title),
                    symbol: kind.symbol,
                    isSelected: store.fields.kind == kind
                ) { store.send(.binding(.set(\.fields.kind, kind))) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var photosCard: some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(L10n.recAssetPhotosTitle, symbol: "camera")
            PhotoShelf(
                photos: store.photos,
                room: store.remainingPhotoSlots,
                isPreparing: store.isPreparingPhotos,
                onPicked: { store.send(.photosPicked($0)) },
                onRemove: { store.send(.photoRemoved($0)) }
            )
        }
    }

    private var moreCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: store.showsMore ? 16 : 0) {
                Button { store.send(.moreToggled) } label: {
                    HStack {
                        Text(L10n.recAssetMoreTitle).font(.subheadline.weight(.medium))
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Palette.accessory)
                            .rotationEffect(.degrees(store.showsMore ? 0 : -90))
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isHeader)

                if store.showsMore {
                    VStack(alignment: .leading, spacing: 16) {
                        Divider().opacity(0.4)
                        TextField(text: $store.fields.brand) { Text(L10n.recAssetBrandPlaceholder) }
                            .font(.subheadline)
                            .textInputAutocapitalization(.words)
                        TextField(text: $store.fields.model) { Text(L10n.recAssetModelPlaceholder) }
                            .font(.subheadline)
                        TextField(text: $store.fields.serial) { Text(L10n.recAssetSerialPlaceholder) }
                            .font(.subheadline)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()

                        Divider().opacity(0.4)

                        Toggle(isOn: $store.hasBought) {
                            Text(L10n.recAssetBoughtTitle).font(.subheadline)
                        }
                        if store.hasBought {
                            DatePicker(
                                selection: $store.boughtAt,
                                in: ...Date(),
                                displayedComponents: .date
                            ) { Text(L10n.recAssetBoughtOn).font(.caption) }
                                .datePickerStyle(.compact)
                        }

                        Toggle(isOn: $store.hasWarranty) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(L10n.issuesWarrantyTitle).font(.subheadline)
                                Text(L10n.recAssetWarrantyHint)
                                    .font(.caption)
                                    .foregroundStyle(.secondaryText)
                            }
                        }
                        if store.hasWarranty {
                            DatePicker(
                                selection: $store.warrantyUntil,
                                displayedComponents: .date
                            ) { Text(L10n.issuesWarrantyUntilLabel).font(.caption) }
                                .datePickerStyle(.compact)
                        }

                        Divider().opacity(0.4)

                        RecordField(title: L10n.recAssetPriceTitle) {
                            HStack(spacing: 10) {
                                TextField(text: $store.priceText) { Text(verbatim: "0") }
                                    .font(.system(.title3, design: .rounded, weight: .semibold))
                                    .keyboardType(.decimalPad)
                                    .monospacedDigit()
                                Button { isPickingCurrency = true } label: {
                                    HStack(spacing: 3) {
                                        Text(store.currency).font(.caption.weight(.semibold))
                                        Image(systemName: "chevron.up.chevron.down")
                                            .font(.system(size: 8, weight: .bold))
                                    }
                                    .foregroundStyle(.secondaryText)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .glassEffect(.regular.interactive(), in: .capsule)
                                    .contentShape(.capsule)
                                }
                                .buttonStyle(.plain)
                                .hostedSheet(isPresented: $isPickingCurrency) {
                                    CurrencyPicker(
                                        selected: store.currency,
                                        used: [store.currency] + CurrencyDefaults.recent
                                            .filter { $0 != store.currency }
                                    ) { code in store.send(.binding(.set(\.currency, code))) }
                                }
                            }
                        }

                        Divider().opacity(0.4)

                        TextField(text: $store.fields.manualURL) { Text(L10n.recAssetManualPlaceholder) }
                            .font(.subheadline)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                        TextField(text: $store.fields.notes, axis: .vertical) {
                            Text(L10n.recNotesPlaceholder)
                        }
                        .font(.subheadline)
                        .lineLimit(2...6)
                    }
                    .transition(.opacity.combined(with: .offset(y: -6)))
                }
            }
        }
    }
}
