import ComposableArchitecture
import SwiftUI

struct ComposeRecipeSheet: View {
    @Bindable var store: StoreOf<ComposeRecipeFeature>

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                linkSection

                Section {
                    TextField(text: $store.title) { Text(L10n.recipesNewRecipeTitleField) }
                    TextField(text: $store.summary, axis: .vertical) {
                        Text(L10n.recipesComposeSummaryLabel)
                    }
                    .lineLimit(2...4)
                }

                Section {
                    Stepper(value: $store.prepTime, in: 0...240, step: 5) {
                        LabeledContent {
                            Text(L10n.recipesCardTimeFormat(store.prepTime))
                        } label: {
                            Text(L10n.recipesNewRecipePrepTimePicker)
                        }
                    }
                    Stepper(value: $store.cookTime, in: 0...480, step: 5) {
                        LabeledContent {
                            Text(L10n.recipesCardTimeFormat(store.cookTime))
                        } label: {
                            Text(L10n.recipesNewRecipeCookTimePicker)
                        }
                    }
                    Stepper(value: $store.servings, in: 1...20) {
                        LabeledContent {
                            // The one number this control exists to change.
                            Text(store.servings, format: .number)
                                .monospacedDigit()
                                .contentTransition(.numericText(value: Double(store.servings)))
                                .animation(Motion.spring, value: store.servings)
                        } label: {
                            Text(L10n.recipesNewRecipeServingsPicker)
                        }
                    }
                    Picker(selection: $store.difficulty) {
                        ForEach(Recipe.Difficulty.allCases, id: \.self) { difficulty in
                            Text(difficulty.title).tag(difficulty)
                        }
                    } label: {
                        Text(L10n.recipesNewRecipeDifficultyPicker)
                    }
                }

                listSection(
                    title: L10n.recipesDetailIngredientsTitle,
                    addTitle: L10n.recipesComposeAddIngredient,
                    values: $store.ingredients,
                    onAdd: { store.send(.addIngredientTapped) },
                    onRemove: { store.send(.removeIngredient($0)) }
                )

                listSection(
                    title: L10n.recipesDetailStepsTitle,
                    addTitle: L10n.recipesComposeAddStep,
                    values: $store.steps,
                    onAdd: { store.send(.addStepTapped) },
                    onRemove: { store.send(.removeStep($0)) }
                )

                Section {
                    // A wrapping row of chips: tags are a small closed set, so a
                    // picker would hide them behind an extra tap.
                    FlowLayout(spacing: 8) {
                        ForEach(RecipeTag.suggestions, id: \.self) { tag in
                            Chip(tag, isSelected: store.tags.contains(tag)) {
                                store.send(.tagToggled(tag))
                            }
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text(L10n.recipesComposeTagsLabel)
                } footer: {
                    Text(L10n.recipesNewRecipeTagsLimitInfo(RecipeTag.maxSelectable))
                }

                if let error = store.inlineError {
                    Section {
                        Label { Text(error) } icon: {
                            Image(systemName: "exclamationmark.circle.fill")
                        }
                        .foregroundStyle(Palette.dangerText)
                    }
                }
            }
            .navigationTitle(Text(L10n.recipesComposeTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() } label: { Text(L10n.commonCancel) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { store.send(.submitTapped) } label: {
                        if store.isSubmitting {
                            ProgressView().controlSize(.small)
                        } else {
                            Text(L10n.commonSave).bold()
                        }
                    }
                    .disabled(!store.canSubmit)
                }
            }
        }
    }

    /// A recipe from a link: the server reads the page. Plus.
    private var linkSection: some View {
        Section {
            HStack(spacing: 10) {
                TextField(text: $store.linkText) { Text(L10n.recipesComposeLinkField) }
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit { store.send(.importLinkTapped) }
                if store.isImporting {
                    ProgressView().controlSize(.small)
                } else {
                    Button { store.send(.importLinkTapped) } label: {
                        Text(L10n.recipesComposeLinkButton).font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    .disabled(!store.canImport)
                    .proLocked(.recipeImport, placement: .inset)
                }
            }
        } header: {
            Text(L10n.recipesComposeLinkHeader)
        } footer: {
            if let name = store.sourceName ?? store.sourceURL {
                Text(L10n.recipesComposeFromSource(name))
            }
        }
    }

    @ViewBuilder
    private func listSection(
        title: LocalizedStringResource,
        addTitle: LocalizedStringResource,
        values: Binding<[String]>,
        onAdd: @escaping () -> Void,
        onRemove: @escaping (Int) -> Void
    ) -> some View {
        Section {
            ForEach(values.indices, id: \.self) { index in
                HStack {
                    TextField(text: values[index], axis: .vertical) {
                        Text(title)
                    }
                    if values.wrappedValue.count > 1 {
                        Button(role: .destructive) { onRemove(index) } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(Palette.danger)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Button(action: onAdd) {
                Label { Text(addTitle) } icon: { Image(systemName: "plus.circle") }
            }
        } header: {
            Text(title)
        }
    }
}
