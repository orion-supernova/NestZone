import ComposableArchitecture
import SwiftUI

/// A recipe: a photograph first, then what you need and how it goes.
///
/// The hero moves at half the speed of the page (a visual effect, so the
/// scroll never invalidates the view), and the title moves into the bar once
/// the picture has gone. Cooking replaces the page in place, from below.
struct RecipeDetailView: View {
    @Bindable var store: StoreOf<RecipeDetailFeature>

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Whether the title has moved into the bar. A Bool on purpose: the scroll
    /// callback only fires when it flips, not on every frame.
    @State private var showsBarTitle = false
    @State private var servingTaps = 0

    private let heroHeight: CGFloat = 340
    /// How far the page has to scroll before the title is in the bar: the
    /// hero's title is out of sight by then.
    private let titleThreshold: CGFloat = 330

    var body: some View {
        ZStack {
            if store.isCooking {
                RecipeCookingView(store: store)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom))
            } else {
                overview
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? Motion.fade : Motion.travel, value: store.isCooking)
        .background(Backdrop(tint: theme.accent))
        .task { await store.send(.task).finish() }
        .alert($store.scope(state: \.alert, action: \.alert))
        .hostedSheet(
            item: $store.scope(state: \.compose, action: \.compose)
        ) { ComposeRecipeSheet(store: $0) }
        .navigationBarBackButtonHidden(store.isCooking)
        .toolbarVisibility(store.isCooking ? .hidden : .automatic, for: .navigationBar)
        .toolbarVisibility(store.isCooking ? .hidden : .automatic, for: .tabBar)
        .toolbar {
            if !store.canSaveToHome, !store.isCooking {
                // One menu, the pushed screen's one extra: change it, or delete it.
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button { store.send(.editTapped) } label: {
                            Label { Text(L10n.recipeEditAction) } icon: { Image(systemName: "pencil") }
                        }
                        Button(role: .destructive) { store.send(.deleteTapped) } label: {
                            Label { Text(L10n.commonDelete) } icon: { Image(systemName: "trash") }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel(Text(L10n.commonMore))
                }
            }
        }
    }

    // MARK: The page

    private var overview: some View {
        ScrollView {
            VStack(spacing: 0) {
                hero
                photoCredit
                VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
                    if let summary = store.recipe.summary {
                        Text(summary)
                            .font(.callout)
                            .foregroundStyle(.secondaryText)
                            .appear(0)
                    }
                    facts.appear(1)
                    ingredients.appear(2)
                    stepsPreview.appear(3)
                    actions.appear(4)
                }
                .padding(Metrics.screenPadding)
                .padding(.bottom, 72)
            }
        }
        .ignoresSafeArea(edges: .top)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > titleThreshold
        } action: { _, past in
            showsBarTitle = past
        }
        .navigationTitle(showsBarTitle ? store.recipe.title : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(showsBarTitle ? .automatic : .hidden, for: .navigationBar)
        .safeAreaInset(edge: .bottom) { bottomBar }
        .animation(Motion.spring, value: store.addedToList)
    }

    @ViewBuilder
    private var hero: some View {
        // A saved recipe's cover can be changed with a tap; a bundled one is
        // the app's, and has no id to put a photo against.
        if store.canSaveToHome {
            heroPicture
        } else {
            RecipeCoverEditor(
                hasPhoto: store.recipe.imageURL != nil,
                hasIcon: store.recipe.icon != nil,
                isBusy: store.coverBusy,
                onPhoto: { store.send(.coverPhotoPicked($0)) },
                onIcon: { store.send(.coverIconPicked($0)) },
                onAutomatic: { store.send(.coverAutomaticTapped) }
            ) {
                heroPicture
                    .overlay(alignment: .topTrailing) { coverBadge }
            }
        }
    }

    /// Says the picture can be changed. It sits low, clear of the bar.
    private var coverBadge: some View {
        ZStack {
            if store.coverBusy {
                ProgressView().tint(.white)
            } else {
                Image(systemName: "camera.fill")
            }
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(RecipeChrome.onPhoto)
        .frame(width: 34, height: 34)
        .background(RecipeChrome.badge, in: .circle)
        .padding(.trailing, Metrics.screenPadding)
        .padding(.top, 110)
        .accessibilityHidden(true)
    }

    private var heroPicture: some View {
        ZStack(alignment: .bottomLeading) {
            // In an overlay: a wide photo that fills the height would otherwise
            // make the whole page as wide as itself.
            Color.clear
                .overlay {
                    RecipeArt(recipe: store.recipe, size: CGSize(width: 430, height: heroHeight), isHero: true)
                }
                .frame(height: heroHeight)
                .visualEffect { [reduceMotion] content, proxy in
                    // Reduce Motion: the picture scrolls with the page, no travel or stretch.
                    // Half the speed of the page on the way up; held to the top
                    // and stretched when pulled down.
                    let minY = proxy.frame(in: .scrollView(axis: .vertical)).minY
                    return content
                        .offset(y: !reduceMotion && minY < 0 ? -minY * 0.5 : 0)
                        .scaleEffect(!reduceMotion && minY > 0 ? 1 + minY / 400 : 1, anchor: .bottom)
                }

            Rectangle().fill(RecipeChrome.scrim).frame(height: 190).allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 8) {
                RecipeOriginLabel(recipe: store.recipe, onPhoto: true)
                Text(store.recipe.title)
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(RecipeChrome.onPhoto)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.bottom, 18)
        }
        .frame(height: heroHeight)
        .clipped()
        .contentShape(.rect)
    }

    /// Under a bundled photo: who took it, where it is from and under which
    /// licence, each linked to its page.
    @ViewBuilder
    private var photoCredit: some View {
        if let credit = BundledPhotos.photo(for: store.recipe)?.credit, credit.isUsable {
            PhotoCreditText(credit)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.top, 8)
        }
    }

    private var facts: some View {
        GlassGroup {
            HStack(spacing: Metrics.stackSpacing) {
                if let minutes = store.recipe.totalMinutes {
                    Fact(symbol: "clock", value: "\(minutes)m", label: L10n.recipesDetailTimeTotalFormat(minutes))
                }
                if let difficulty = store.recipe.difficulty {
                    Fact(
                        symbol: "chart.bar",
                        value: String(localized: difficulty.title),
                        label: L10n.recipesNewRecipeDifficultyPicker
                    )
                }
                if let source = sourceLink {
                    source
                }
            }
        }
    }

    /// A web recipe says where it is from, and the name is the link.
    private var sourceLink: Link<Fact>? {
        guard store.recipe.origin == .web, let urlString = store.recipe.sourceURL,
              let url = URL(string: urlString) else { return nil }
        return Link(destination: url) {
            Fact(symbol: "globe", value: store.recipe.sourceLabel ?? "", label: L10n.recipesOriginWeb)
        }
    }

    // MARK: Ingredients, with a servings scaler

    private var ingredients: some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(L10n.recipesDetailIngredientsTitle, symbol: "list.bullet")
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    if store.canScale { servingsRow }
                    ForEach(store.recipe.ingredients.indices, id: \.self) { index in
                        IngredientRow(
                            original: store.recipe.ingredients[index],
                            scaled: store.state.scaledLine(at: index),
                            isChecked: store.checkedIngredients.contains(index)
                        ) { store.send(.ingredientToggled(index)) }
                    }
                    if !store.recipe.ingredients.isEmpty {
                        Text(L10n.recipesDetailTickHint)
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                }
            }
        }
    }

    private var servingsRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Text(L10n.recipesNewRecipeServingsPicker).font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                stepButton("minus", L10n.recipesDetailFewer, -1)
                // A control's number: it pops. The amounts below count instead.
                Text(store.servings, format: .number)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(store.servings)))
                    .animation(reduceMotion ? nil : Motion.pop, value: store.servings)
                    .frame(minWidth: 28)
                stepButton("plus", L10n.recipesDetailMore, 1)
            }
            if store.servingsFromHome {
                Label { Text(L10n.recipesDetailServingsFromHome) } icon: { Image(systemName: "house.fill") }
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                    .transition(.opacity)
            }
        }
        .animation(Motion.fade, value: store.servingsFromHome)
        .sensoryFeedback(.selection, trigger: servingTaps)
    }

    private func stepButton(_ symbol: String, _ label: LocalizedStringResource, _ delta: Int) -> some View {
        Button {
            servingTaps += 1
            store.send(.servingsStepped(delta))
        } label: {
            Image(systemName: symbol)
                .font(.subheadline.weight(.bold))
                .frame(width: 32, height: 32)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel(Text(label))
    }

    private var stepsPreview: some View {
        VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
            SectionHeader(L10n.recipesDetailStepsTitle, symbol: "list.number")
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(store.recipe.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(index + 1)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(theme.onAccent)
                                .frame(width: 22, height: 22)
                                .background(theme.accentFill, in: .circle)
                            Text(step)
                                .font(.subheadline)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
        }
    }

    // MARK: Actions

    /// Three states, and the button says which it is in: nothing on the list,
    /// some of it on the list, all of it.
    private var addToListTitle: LocalizedStringResource {
        if store.isFullyOnList { return L10n.recipesDetailGoToList }
        if store.ingredientsOnList > 0 || !store.checkedIngredients.isEmpty {
            return L10n.recipesDetailAddMissing(store.toBuyIndices.count)
        }
        return L10n.recipesDetailAddToShopping
    }

    @ViewBuilder
    private var actions: some View {
        VStack(spacing: Metrics.stackSpacing) {
            // Cooking and saving are independent: a recipe you are browsing in
            // Explore is just as cookable as one you already own.
            if store.canCook, store.canSaveToHome {
                SecondaryButton(L10n.recipesDetailStartCooking, symbol: "flame.fill") {
                    store.send(.beginCookingTapped)
                }
            }
            // Only for a recipe the home actually has — a bundled sample has no
            // id a meal plan could point at until it is saved — and only when
            // it is not already on tonight's menu, where the offer was noise.
            if !store.canSaveToHome, !store.isTonightsDinner {
                SecondaryButton(L10n.recipesDetailPlanTonight, symbol: "moon.stars.fill") {
                    store.send(.planTonightTapped)
                }
                .disabled(store.isPlanning)
                .transition(.opacity.combined(with: .move(edge: .top)))
            } else if store.isTonightsDinner {
                // Said, not offered.
                Label {
                    Text(L10n.recipesDetailPlannedTonight)
                } icon: {
                    Image(systemName: "moon.stars.fill")
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondaryText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .transition(.opacity)
            }

            // Sending what is still to buy over is useful whether or not the
            // recipe is saved, and whether or not you cook it today.
            if !store.recipe.ingredients.isEmpty,
               !(store.toBuyIndices.isEmpty && store.ingredientsOnList == 0) {
                VStack(spacing: 6) {
                    SecondaryButton(addToListTitle, symbol: store.isFullyOnList ? "cart" : "cart.badge.plus") {
                        store.send(store.isFullyOnList ? .goToShoppingTapped : .addToShoppingTapped)
                    }
                    .disabled(store.isAddingToList)

                    // What the button would leave behind, said before it is
                    // tapped rather than after.
                    if store.ingredientsOnList > 0 {
                        Text(store.isFullyOnList
                            ? L10n.recipesDetailAllOnList
                            : L10n.recipesDetailOnListCount(
                                store.ingredientsOnList, store.recipe.ingredients.count
                            ))
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                            .contentTransition(.numericText())
                            .transition(.opacity)
                    }
                }
                .animation(Motion.spring, value: store.ingredientsOnList)
            }
        }
        .animation(Motion.spring, value: store.isTonightsDinner)
        .animation(Motion.spring, value: store.toBuyIndices.count)
    }

    /// The one thing this page is for, floating over it: cook it, or, for a
    /// recipe from Explore, keep it.
    private var bottomBar: some View {
        VStack(spacing: 8) {
            if let added = store.addedToList {
                AddedToListToast(count: added) { store.send(.goToShoppingTapped) }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            // From 26.1 the tab bar's accessory carries this button, beside
            // the minimised tab (`MainFeature.pageAction`, `PageActionBar`);
            // before it the accessory cannot come and go, so it floats here.
            if #unavailable(iOS 26.1) {
                if store.canSaveToHome {
                    PrimaryButton(L10n.recipesSaveToCookbook, symbol: "square.and.arrow.down", isLoading: store.isSaving) {
                        store.send(.saveToHomeTapped)
                    }
                } else if store.canCook {
                    PrimaryButton(L10n.recipesDetailStartCooking, symbol: "flame.fill") {
                        store.send(.beginCookingTapped)
                    }
                }
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
        .padding(.bottom, 8)
    }
}

/// One ingredient: a tick, the amount (which counts when the servings change)
/// and the rest of the line.
private struct IngredientRow: View {
    let original: String
    let scaled: IngredientLine.Scaled?
    let isChecked: Bool
    let toggle: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: toggle) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isChecked ? Palette.success : Palette.textSecondary)
                    .contentTransition(.symbolEffect(.replace))
                    .scaleEffect(isChecked || reduceMotion ? 1 : 0.92)
                    .animation(reduceMotion ? nil : Motion.release, value: isChecked)
                line
                    .font(.subheadline)
                    .strikethrough(isChecked)
                    .foregroundStyle(isChecked ? Palette.textSecondary : .primary)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isChecked)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChecked ? .isSelected : [])
    }

    @ViewBuilder
    private var line: some View {
        if let scaled, let amount = scaled.amount {
            // Amounts are data: they count to the new number and never bounce.
            Text("\(Text(amount).fontWeight(.semibold)) \(scaled.rest)")
                .contentTransition(.numericText(value: scaled.value))
                .animation(reduceMotion ? nil : Motion.dataDraw, value: scaled)
        } else {
            Text(original)
        }
    }
}

private struct Fact: View {
    let symbol: String
    let value: String
    let label: LocalizedStringResource

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.callout).foregroundStyle(.accentText)
            Text(value).font(.system(.headline, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption).foregroundStyle(.secondaryText).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .glassCard(cornerRadius: Metrics.tightRadius)
    }
}

/// Confirms a batch of ingredients landing on the shopping list, and offers the
/// one thing a person wants next.
struct AddedToListToast: View {
    let count: Int
    let goToList: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: count > 0 ? "checkmark.circle.fill" : "cart")
                .font(.callout)
                .foregroundStyle(count > 0 ? Palette.success : Palette.textSecondary)
                .symbolEffect(.bounce, options: .nonRepeating, value: count)

            Text(count > 0
                ? L10n.recipesDetailAddedCount(count)
                : L10n.recipesDetailAlreadyOnList)
                .font(.subheadline)
                .lineLimit(1)

            Spacer(minLength: 0)

            Button(action: goToList) {
                Text(L10n.recipesDetailGoToList)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .contentShape(.capsule)
            }
            .buttonStyle(.pressable)
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.vertical, 6)
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityElement(children: .combine)
    }
}
