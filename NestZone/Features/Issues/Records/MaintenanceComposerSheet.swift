import ComposableArchitecture
import SwiftUI

struct MaintenanceComposerSheet: View {
    @Bindable var store: StoreOf<MaintenanceComposerFeature>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.sectionSpacing) {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            TextField(text: $store.fields.title) { Text(L10n.recJobTitlePlaceholder) }
                                .font(.body.weight(.medium))
                                .textInputAutocapitalization(.sentences)
                            Divider().opacity(0.4)
                            DatePicker(
                                selection: $store.fields.firstDue,
                                displayedComponents: [.date, .hourAndMinute]
                            ) { Text(L10n.recJobFirstDue).font(.subheadline) }
                                .datePickerStyle(.compact)
                        }
                    }
                    .appear(0)

                    repeatPicker.appear(1)
                    if !store.assets.isEmpty { assetPicker.appear(2) }
                    assigneeCard.appear(3)

                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Toggle(isOn: $store.fields.autoChore) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(L10n.recJobAutoChore).font(.subheadline)
                                    Text(L10n.recJobAutoChoreHint)
                                        .font(.caption)
                                        .foregroundStyle(.secondaryText)
                                }
                            }
                            Divider().opacity(0.4)
                            TextField(text: $store.fields.notes, axis: .vertical) {
                                Text(L10n.recNotesPlaceholder)
                            }
                            .font(.subheadline)
                            .lineLimit(2...6)
                        }
                    }
                    .appear(4)

                    if let error = store.inlineError { RecordInlineError(message: error) }
                }
                .padding(Metrics.screenPadding)
                .shake(on: store.shakes)
            }
            .background(Backdrop(tint: theme.accent))
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(Text(store.isEditing ? L10n.recJobEditTitle : L10n.recJobNewTitle))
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
            .task { await store.send(.task).finish() }
            .animation(Motion.fade, value: store.inlineError)
        }
    }

    private var repeatPicker: some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(L10n.recJobRepeatTitle, symbol: "arrow.triangle.2.circlepath")
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(MaintenanceComposerFeature.State.presets, id: \.self) { preset in
                    Chip(
                        String(localized: preset.summary),
                        isSelected: store.fields.every == preset
                    ) { store.send(.repeatTapped(preset)) }
                }
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    Stepper(value: $store.fields.every.n, in: 1...60) {
                        Text(store.fields.every.summary).font(.subheadline.weight(.medium))
                    }
                    FlowLayout(spacing: 8, lineSpacing: 8) {
                        ForEach(EveryUnit.allCases) { unit in
                            Chip(
                                String(localized: unit.title(count: store.fields.every.n)),
                                isSelected: store.fields.every.unit == unit
                            ) { store.send(.unitTapped(unit)) }
                        }
                    }
                }
            }
        }
    }

    private var assetPicker: some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(L10n.recJobAssetTitle, symbol: "washer")
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(store.assets) { asset in
                    Chip(
                        asset.name,
                        symbol: asset.kind.symbol,
                        isSelected: store.fields.assetID == asset.id
                    ) { store.send(.assetTapped(asset.id)) }
                }
            }
        }
    }

    private var assigneeCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.recJobAssignee)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                ScrollView(.horizontal) {
                    HStack(spacing: 14) {
                        ForEach(store.orderedMembers) { member in
                            let isSelected = store.fields.assigneeID == member.id
                            Button { store.send(.assigneeTapped(member.id)) } label: {
                                VStack(spacing: 4) {
                                    Avatar(user: member, size: 44, viewable: false)
                                        .overlay {
                                            Circle().strokeBorder(
                                                isSelected ? theme.accent : .clear, lineWidth: 3
                                            )
                                            .padding(-3)
                                        }
                                    Text(member.id == store.currentUserID
                                        ? String(localized: L10n.issuesYou)
                                        : member.displayName)
                                        .font(.caption)
                                        .lineLimit(1)
                                        .frame(maxWidth: 64)
                                }
                                .padding(.vertical, 4)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                    .padding(.horizontal, 4)
                }
                .scrollIndicators(.hidden)
            }
        }
    }
}
