import ComposableArchitecture
import SwiftUI

struct ComposeRecipeSheet: View {
    @Bindable var store: StoreOf<ComposeRecipeFeature>

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                // Reading a page is for a new recipe; an edit starts from the
                // one that is there.
                if !store.isEditing { linkSection }

                Section {
                    TextField(text: $store.title) { Text(L10n.recipesNewRecipeTitleField) }
                    TextField(text: $store.summary, axis: .vertical) {
                        Text(L10n.recipesComposeSummaryLabel)
                    }
                    .lineLimit(2...4)
                }

                Section {
                    Stepper(value: $store.prepTime, in: 0...10080, step: 5) {
                        LabeledContent {
                            Text(L10n.recipesCardTimeFormat(store.prepTime))
                        } label: {
                            Text(L10n.recipesNewRecipePrepTimePicker)
                        }
                    }
                    Stepper(value: $store.cookTime, in: 0...10080, step: 5) {
                        LabeledContent {
                            Text(L10n.recipesCardTimeFormat(store.cookTime))
                        } label: {
                            Text(L10n.recipesNewRecipeCookTimePicker)
                        }
                    }
                    Stepper(value: $store.servings, in: 1...100) {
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

                ingredientsSection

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
            .navigationTitle(Text(store.isEditing ? L10n.recipeEditTitle : L10n.recipesComposeTitle))
            .navigationBarTitleDisplayMode(.inline)
            .task { store.send(.task) }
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

    /// The ingredient lines, each with what the server reads in it: amount,
    /// unit and name as small chips, or a quiet note where a line will be
    /// listed but not counted. It is what the week's list sums, so seeing it
    /// while typing is how a "2 cups flour" stays a "2 cups flour".
    private var ingredientsSection: some View {
        Section {
            ForEach(store.ingredients.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        TextField(text: $store.ingredients[index], axis: .vertical) {
                            Text(L10n.recipesDetailIngredientsTitle)
                        }
                        if store.ingredients.count > 1 {
                            Button(role: .destructive) { store.send(.removeIngredient(index)) } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(Palette.danger)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(L10n.commonRemove))
                        }
                    }
                    let line = store.ingredients[index].trimmingCharacters(in: .whitespacesAndNewlines)
                    if let parsed = store.parsedByLine[line] {
                        IngredientReadChips(parsed: parsed)
                            .transition(.opacity)
                    }
                }
                .animation(Motion.fade, value: store.parsedByLine[store.ingredients[index].trimmingCharacters(in: .whitespacesAndNewlines)])
            }
            Button { store.send(.addIngredientTapped) } label: {
                Label { Text(L10n.recipesComposeAddIngredient) } icon: { Image(systemName: "plus.circle") }
            }
        } header: {
            Text(L10n.recipesDetailIngredientsTitle)
        } footer: {
            Text(L10n.recipeComposeReadFooter)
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

/// One ingredient line as the server reads it: "2 · cup · flour", or a note
/// that it will be listed but not summed.
private struct IngredientReadChips: View {
    let parsed: ParsedIngredient

    var body: some View {
        if parsed.ok {
            FlowLayout(spacing: 6) {
                if let qty = parsed.qty {
                    chip { Text(qty, format: .number.precision(.fractionLength(0...2))) }
                }
                if let unit = parsed.unit, parsed.qty != nil, unit != "pc" {
                    chip { Text(PrepFormat.unitResource(unit)) }
                }
                chip { Text(verbatim: parsed.name) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: accessibility))
        } else {
            Label { Text(L10n.recipeComposeUnread) } icon: { Image(systemName: "questionmark.circle") }
                .font(.caption)
                .foregroundStyle(.secondaryText)
        }
    }

    private func chip<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .font(.caption.weight(.medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.quaternary, in: .capsule)
    }

    private var accessibility: String {
        [PrepFormat.amount(parsed.qty, parsed.unit), parsed.name].compactMap { $0 }.joined(separator: " ")
    }
}
