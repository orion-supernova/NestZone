import ComposableArchitecture
import SwiftUI

struct ContactComposerSheet: View {
    @Bindable var store: StoreOf<ContactComposerFeature>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.sectionSpacing) {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            TextField(text: $store.fields.name) { Text(L10n.recContactNamePlaceholder) }
                                .font(.body.weight(.medium))
                                .textContentType(.name)
                                .textInputAutocapitalization(.words)
                            Divider().opacity(0.4)
                            TextField(text: $store.fields.phone) { Text(L10n.recContactPhonePlaceholder) }
                                .font(.subheadline)
                                .keyboardType(.phonePad)
                                .textContentType(.telephoneNumber)
                            TextField(text: $store.fields.email) { Text(L10n.recContactEmailPlaceholder) }
                                .font(.subheadline)
                                .keyboardType(.emailAddress)
                                .textContentType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                    }
                    .appear(0)

                    VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
                        SectionHeader(L10n.recContactRoleTitle, symbol: "person.text.rectangle")
                        FlowLayout(spacing: 8, lineSpacing: 8) {
                            ForEach(ContactRole.allCases) { role in
                                Chip(
                                    String(localized: role.title),
                                    symbol: role.symbol,
                                    isSelected: store.fields.role == role
                                ) { store.send(.binding(.set(\.fields.role, role))) }
                            }
                        }
                    }
                    .appear(1)

                    GlassCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L10n.recContactRatingTitle)
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                            StarRating(rating: store.fields.rating) { store.send(.ratingSelected($0)) }
                            Divider().opacity(0.4)
                            TextField(text: $store.fields.notes, axis: .vertical) {
                                Text(L10n.recNotesPlaceholder)
                            }
                            .font(.subheadline)
                            .lineLimit(2...6)
                        }
                    }
                    .appear(2)

                    if let error = store.inlineError { RecordInlineError(message: error) }
                }
                .padding(Metrics.screenPadding)
                .shake(on: store.shakes)
            }
            .background(Backdrop(tint: theme.accent))
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(Text(store.isEditing ? L10n.recContactEditTitle : L10n.recContactNewTitle))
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
            .animation(Motion.fade, value: store.inlineError)
        }
    }
}
