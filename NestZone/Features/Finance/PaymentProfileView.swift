import ComposableArchitecture
import SwiftUI

/// Settings → How to pay me, and the same page over the settle-up sheet.
struct PaymentProfileView: View {
    @Bindable var store: StoreOf<PaymentProfileFeature>
    /// A sheet carries its own Save and Cancel; a pushed page only Save.
    var isSheet = false

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section {
                field(
                    L10n.moneyPayMeIban, symbol: "building.columns",
                    text: $store.iban, problem: store.ibanProblem,
                    capitalization: .characters, contentType: nil
                )
                field(
                    L10n.moneyPayMeHolder, symbol: "person.text.rectangle",
                    text: $store.holder, problem: store.holderProblem,
                    capitalization: .words, contentType: .name
                )
                if store.wantsHolder {
                    Text(L10n.moneyPayMeHolderHint)
                        .font(.footnote)
                        .foregroundStyle(.secondaryText)
                }
            } header: {
                Text(L10n.moneyPayMeBankTitle)
            } footer: {
                Text(L10n.moneyPayMeBankFooter)
            }

            Section {
                field(
                    L10n.moneyPayMeRevolut, symbol: "r.circle",
                    text: $store.revolut, problem: store.revolutProblem,
                    capitalization: .never, contentType: nil
                )
                field(
                    L10n.moneyPayMePaypal, symbol: "p.circle",
                    text: $store.paypal, problem: store.paypalProblem,
                    capitalization: .never, contentType: nil
                )
                field(
                    L10n.moneyPayMeSwish, symbol: "phone",
                    text: $store.swish, problem: store.swishProblem,
                    capitalization: .never, contentType: .telephoneNumber, keyboard: .phonePad
                )
            } header: {
                Text(L10n.moneyPayMeAppsTitle)
            } footer: {
                Text(L10n.moneyPayMePrivacy)
            }

            if let error = store.inlineError {
                Section {
                    Label { Text(error) } icon: { Image(systemName: "exclamationmark.circle.fill") }
                        .font(.footnote)
                        .foregroundStyle(Palette.dangerText)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .settingsRows()
        .background(Backdrop(tint: theme.accent))
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(Text(L10n.moneyPayMeTitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isSheet {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() } label: { Text(L10n.commonCancel) }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button { store.send(.saveTapped) } label: {
                    if store.isSaving {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(L10n.commonSave).bold()
                    }
                }
                .disabled(!store.canSave)
            }
        }
        .task { await store.send(.task).finish() }
        .shake(on: store.refusals)
        .sensoryFeedback(.warning, trigger: store.refusals)
        .animation(Motion.fade, value: store.inlineError)
    }

    private func field(
        _ title: LocalizedStringResource,
        symbol: String,
        text: Binding<String>,
        problem: LocalizedStringResource?,
        capitalization: TextInputAutocapitalization,
        contentType: UITextContentType?,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .foregroundStyle(Palette.accessory)
                    .frame(width: 22)
                    .accessibilityHidden(true)
                TextField(text: text) { Text(title) }
                    .textInputAutocapitalization(capitalization)
                    .autocorrectionDisabled()
                    .keyboardType(keyboard)
                    .textContentType(contentType)
                    .accessibilityLabel(Text(title))
                if problem == nil, !text.wrappedValue.isEmpty {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Palette.success)
                        .transition(.opacity)
                        .accessibilityHidden(true)
                }
            }
            if let problem {
                Text(problem)
                    .font(.caption)
                    .foregroundStyle(Palette.dangerText)
                    .padding(.leading, 32)
                    .transition(.opacity)
            }
        }
        .animation(Motion.fade, value: problem == nil)
    }
}
