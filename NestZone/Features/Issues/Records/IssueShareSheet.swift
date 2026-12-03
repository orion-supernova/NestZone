import ComposableArchitecture
import SwiftUI

/// Options for a landlord link, and then the link.
struct IssueShareSheet: View {
    @Bindable var store: StoreOf<IssueShareFeature>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var showsActivity = false
    @State private var copies = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.sectionSpacing) {
                    if let url = store.url, let created = store.created {
                        result(url, created)
                    } else {
                        options
                    }
                }
                .padding(Metrics.screenPadding)
                .shake(on: store.shakes)
            }
            .background(Backdrop(tint: theme.accent))
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(Text(L10n.recShareTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Text(store.created == nil ? L10n.commonCancel : L10n.commonDone)
                    }
                }
            }
            .sheet(isPresented: $showsActivity) {
                if let url = store.url {
                    ActivityView(items: [url]).presentationDetents([.medium, .large])
                }
            }
            // The link is made and offered in one motion: the person asked
            // to send it, not to look at it.
            .onChange(of: store.created) { _, created in
                if created != nil { showsActivity = true }
            }
            .sensoryFeedback(.success, trigger: store.created)
            .sensoryFeedback(.selection, trigger: copies)
            .animation(Motion.spring, value: store.created)
            .animation(Motion.fade, value: store.inlineError)
        }
    }

    // MARK: - Options

    private var options: some View {
        VStack(spacing: Metrics.sectionSpacing) {
            VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
                SectionHeader(L10n.recShareProblemsTitle, symbol: "wrench.and.screwdriver")
                GlassList {
                    ForEach(store.items) { item in
                        Text(item.title)
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .glassRow(interactive: false)
                    }
                }
            }
            .appear(0)

            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Label { Text(L10n.recShareReadOnlyTitle) } icon: { Image(systemName: "eye") }
                        .font(.subheadline.weight(.semibold))
                    Text(L10n.recShareReadOnlyMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondaryText)
                }
            }
            .appear(1)

            GlassCard {
                VStack(alignment: .leading, spacing: 14) {
                    Toggle(isOn: $store.includeCosts) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(L10n.recShareCosts).font(.subheadline)
                            Text(L10n.recShareCostsHint).font(.caption).foregroundStyle(.secondaryText)
                        }
                    }
                    Divider().opacity(0.4)
                    TextField(text: $store.note, axis: .vertical) { Text(L10n.recShareNotePlaceholder) }
                        .font(.subheadline)
                        .lineLimit(2...5)
                        .textInputAutocapitalization(.sentences)
                    Divider().opacity(0.4)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L10n.recShareValidFor).font(.caption).foregroundStyle(.secondaryText)
                        HStack(spacing: 8) {
                            ForEach(IssueShareFeature.State.dayChoices, id: \.self) { days in
                                Chip(
                                    String(localized: L10n.recShareDays(days)),
                                    isSelected: store.days == days
                                ) { store.send(.binding(.set(\.days, days))) }
                            }
                        }
                    }
                }
            }
            .appear(2)

            if let error = store.inlineError { RecordInlineError(message: error) }

            PrimaryButton(L10n.recShareCreate, symbol: "link", isLoading: store.isCreating) {
                store.send(.createTapped)
            }
            .disabled(!store.canCreate)
            .proLocked(.issues, placement: .inset)
            .appear(3)
        }
    }

    // MARK: - The link

    private func result(_ url: URL, _ created: CreatedShare) -> some View {
        VStack(spacing: Metrics.sectionSpacing) {
            VStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Palette.success)
                    .accessibilityHidden(true)
                Text(L10n.recShareReadyTitle).font(.title3.weight(.semibold))
                Text(L10n.recShareReadyMessage(created.expiresAt.date.formatted(.dateTime.day().month(.wide))))
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)

            GlassCard {
                Text(url.absoluteString)
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
            }

            VStack(spacing: 10) {
                PrimaryButton(L10n.recShareSend, symbol: "square.and.arrow.up") { showsActivity = true }
                SecondaryButton(L10n.recShareCopy, symbol: "doc.on.doc") {
                    UIPasteboard.general.string = url.absoluteString
                    copies += 1
                }
            }

            Text(L10n.recShareOnceNote)
                .font(.caption)
                .foregroundStyle(.secondaryText)
                .multilineTextAlignment(.center)
        }
    }
}
