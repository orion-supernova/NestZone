import ComposableArchitecture
import Foundation

/// One recipe: its page, and cooking it step by step.
@Reducer
public struct RecipeDetailFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var recipe: Recipe
        public var homeID: HomeID
        /// Every stored copy of this dish, including the one on screen.
        ///
        /// Deleting only the row that was opened used to leave a duplicate
        /// behind, which then took its place on the shelf — so the recipe
        /// appeared to come back from the dead. Defaults to just this one for
        /// callers that arrive without a shelf behind them, such as tonight's
        /// dinner card.
        public var duplicateIDs: [RecipeID]
        /// Ingredients the cook already has. What is left is what to buy.
        public var checkedIngredients: Set<Int> = []
        public var isCooking = false
        public var step = 0
        /// The last step is done: the seal is on screen.
        public var isDone = false
        public var isSaving = false
        /// What the last "add to shopping list" did, held briefly so the button
        /// can say so instead of opening an alert. `0` means everything was
        /// already outstanding.
        public var addedToList: Int?
        /// "Add missing" was asked from tonight's card and the list has not
        /// answered yet.
        var isShopRequested = false
        public var isAddingToList = false
        /// Outstanding shopping-list names for this home, lowercased. Live, so
        /// the screen can say what it would actually add rather than offering
        /// to add twelve things that are already in the trolley.
        public var onList: Set<String> = []
        /// True while this recipe is what the household is cooking tonight.
        /// Read from the live meal plan rather than only set by this screen —
        /// arriving from tonight's card and being offered "plan for tonight"
        /// for the meal already planned made no sense at all.
        public var isTonightsDinner = false
        public var isPlanning = false
        public var timer = StepTimer()

        /// The servings the amounts are for. Starts at what the recipe makes;
        /// tonight's "Home for dinner?" answer replaces that, once, for the
        /// recipe that is on tonight's menu, and any tap of the stepper wins.
        public var servings: Int
        public var servingsTouched = false
        /// The servings came from how many are home tonight.
        public var servingsFromHome = false
        /// Plates for tonight, from the house's answers.
        public var eatingTonight: Int?
        /// The ingredient lines, read once for scaling (again after an edit).
        var lines: [IngredientLine]
        /// A cover photo is on its way to the server.
        public var coverBusy = false

        /// The editor, over the page.
        @Presents public var compose: ComposeRecipeFeature.State?
        @Presents public var alert: AlertState<Action.Alert>?

        public init(recipe: Recipe, homeID: HomeID, duplicateIDs: [RecipeID]? = nil) {
            self.recipe = recipe
            self.homeID = homeID
            self.duplicateIDs = duplicateIDs ?? [recipe.id]
            self.servings = recipe.servings ?? 0
            self.lines = recipe.ingredients.map(IngredientLine.init)
        }

        /// A recipe with a serving count can be scaled.
        public var canScale: Bool { baseServings != nil }
        public var baseServings: Int? { recipe.servings.flatMap { $0 > 0 ? $0 : nil } }

        /// How much of the written amounts one serving count is.
        var factor: Double {
            guard let base = baseServings else { return 1 }
            return Double(servings) / Double(base)
        }

        /// An ingredient as it reads at the chosen servings: amounts scaled,
        /// the rest as written.
        func scaledLine(at index: Int) -> IngredientLine.Scaled? {
            guard lines.indices.contains(index) else { return nil }
            return lines[index].scaled(by: factor)
        }

        /// The line as it goes onto the shopping list.
        func shoppingName(at index: Int) -> String {
            guard lines.indices.contains(index) else { return "" }
            let scaled = lines[index].scaled(by: factor)
            guard factor != 1, let amount = scaled.amount else { return recipe.ingredients[index] }
            return "\(amount) \(scaled.rest)".trimmingCharacters(in: .whitespaces)
        }

        /// What still has to be bought: not ticked off, and not already on the
        /// list.
        public var toBuyIndices: [Int] {
            recipe.ingredients.indices.filter {
                !checkedIngredients.contains($0) && !onList.contains(Self.listKey(recipe.ingredients[$0]))
            }
        }

        public var ingredientsOnList: Int {
            recipe.ingredients.filter { onList.contains(Self.listKey($0)) }.count
        }

        public var isFullyOnList: Bool {
            !recipe.ingredients.isEmpty && toBuyIndices.isEmpty && ingredientsOnList > 0
        }

        /// Matched the way the server matches: trimmed and case-folded.
        static func listKey(_ name: String) -> String {
            name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }

        /// A bundled sample can be saved into the home; a saved one can't.
        public var canSaveToHome: Bool { recipe.isSample }

        /// There is something to walk through. Independent of whether the
        /// recipe is saved.
        public var canCook: Bool { !recipe.steps.isEmpty }

        public var progress: Double {
            guard !recipe.steps.isEmpty else { return 0 }
            return Double(step + 1) / Double(recipe.steps.count)
        }

        public var isLastStep: Bool { step >= recipe.steps.count - 1 }
    }

    /// What a recipe's cover is made of, kept to put it back when a write fails.
    public struct Cover: Equatable, Sendable {
        public var icon: String?
        public var image: String?
        public var imageURL: URL?
    }

    /// What a failed cover write puts back: only what did not land, and only
    /// where nothing newer has been chosen since.
    public struct CoverFailure: Equatable, Sendable {
        /// The icon the failed write tried to set (nil for none).
        public var attemptedIcon: String?
        public var restoreIcon: String??
        public var restorePhoto: Cover?
        public var endsUpload = false
    }

    /// A countdown that follows the cook from step to step.
    public struct StepTimer: Equatable, Sendable {
        public var totalSeconds: Int = 0
        public var remainingSeconds: Int = 0
        public var isRunning = false
        /// When it rings. The countdown is read off this, not counted down by
        /// ticks, so a lock screen or a suspended app cannot make it late.
        public var endsAt: Date?
        /// The step it was started on, so the pill can say so.
        public var step = 0

        public init() {}

        public var isActive: Bool { totalSeconds > 0 }
        public var isFinished: Bool { isRunning == false && totalSeconds > 0 && remainingSeconds == 0 }

        public var formatted: String {
            let minutes = remainingSeconds / 60
            let seconds = remainingSeconds % 60
            return String(format: "%d:%02d", minutes, seconds)
        }

        /// How much is left, 1 down to 0: the ring drains.
        public var remaining: Double {
            guard totalSeconds > 0 else { return 0 }
            return Double(remainingSeconds) / Double(totalSeconds)
        }
    }

    public enum Action: Equatable {
        case task
        case ingredientToggled(Int)
        case servingsStepped(Int)
        case beginCookingTapped
        case quitCookingTapped
        case quitConfirmed
        case stepChanged(Int)
        case nextStepTapped
        case previousStepTapped
        case finishTapped
        case finishDismissed
        case timerRequested(seconds: Int)
        case timerTicked
        /// The app came back to the front: re-read the clock.
        case sceneBecameActive
        /// +1 minute on the timer (or a fresh minute if it has rung).
        case timerExtended
        case timerStopped
        case timerFinished
        /// A button on the lock screen or in the Dynamic Island.
        case liveActivityCommand(CookingCommand)
        case shoppingUpdated([ShoppingItem])
        case shoppingUnavailable
        case mealsUpdated([MealPlan])
        case presenceUpdated(PresenceRange)
        case goToShoppingTapped
        case planTonightTapped
        case plannedTonight
        case addToShoppingTapped
        case addedToShopping(Int)
        case addConfirmationExpired
        case saveToHomeTapped
        case saved
        case deleteTapped
        case deleted
        case editTapped
        case compose(PresentationAction<ComposeRecipeFeature.Action>)
        /// The cover: a photo, an icon the house picked, or back to the one
        /// the dish suggests.
        case coverPhotoPicked(PhotoUpload)
        case coverPhotoStored(Recipe)
        case coverIconPicked(String)
        case coverAutomaticTapped
        /// A cover write failed: put the cover back the way it was.
        case coverFailed(CoverFailure, AppError)
        case failed(AppError)
        case alert(PresentationAction<Alert>)
        case delegate(Delegate)

        public enum Alert: Equatable { case confirmQuit }

        @CasePathable
        public enum Delegate: Equatable {
            /// Bubbled to the tab container, which owns navigation.
            case openShoppingList
        }
    }

    private enum CancelID { case cover, timer, addConfirmation, shopping, meals, presence, activityCommands }

    @Dependency(\.recipes) var recipes
    @Dependency(\.shopping) var shopping
    @Dependency(\.meals) var meals
    @Dependency(\.calendarPlus) var calendarPlus
    @Dependency(\.dismiss) var dismiss
    @Dependency(\.continuousClock) var clock
    @Dependency(\.date) var date
    @Dependency(\.push) var push
    @Dependency(\.cookingActivity) var cookingActivity
    @Shared(.theme) var theme
    @Shared(.language) var language

    public init() {}

    /// What tonight's card asked for, taken once.
    ///
    /// Adding what is missing has to know what is already on the list, or it
    /// sends every line, so it waits in state for the list's first answer. A
    /// sample is in no list and has nothing to wait for.
    private func takeOpenIntent(_ state: inout State) -> Effect<Action> {
        @Shared(.recipeOpenIntent) var intent
        guard let wanted = intent, wanted.recipeID == state.recipe.id else { return .none }
        $intent.withLock { $0 = nil }
        if wanted.act == .shop, !state.recipe.isSample {
            state.isShopRequested = true
            return .none
        }
        return afterArrival(cooks: wanted.act == .cook)
    }

    /// Once the push is over: a cover presented during it is dropped.
    private func afterArrival(cooks: Bool) -> Effect<Action> {
        .run { send in
            try await clock.sleep(for: .milliseconds(550))
            await send(cooks ? .beginCookingTapped : .addToShoppingTapped)
        }
    }

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .task:
                let asked = takeOpenIntent(&state)
                // A sample is not in any home's list, so there is nothing to
                // compare it against until it is saved.
                guard !state.recipe.isSample else { return asked }
                return .merge(
                    asked,
                    .run { [homeID = state.homeID] send in
                        for try await items in shopping.byHome(homeID) {
                            await send(.shoppingUpdated(items))
                        }
                    } catch: { _, send in
                        // Without this the screen simply offers to add
                        // everything, which is what it did before it knew any
                        // better. Nothing is added by itself, though.
                        await send(.shoppingUnavailable)
                    }
                    .cancellable(id: CancelID.shopping, cancelInFlight: true),

                    .run { [homeID = state.homeID] send in
                        for try await plans in meals.fromDate(homeID, MealDate.today) {
                            await send(.mealsUpdated(plans))
                        }
                    } catch: { _, _ in
                    }
                    .cancellable(id: CancelID.meals, cancelInFlight: true),

                    // Who is home tonight, for the servings. A read, free for
                    // every house.
                    .run { [homeID = state.homeID] send in
                        let today = MealDate.today
                        for try await range in calendarPlus.presence(homeID, today, today) {
                            await send(.presenceUpdated(range))
                        }
                    } catch: { _, _ in
                    }
                    .cancellable(id: CancelID.presence, cancelInFlight: true)
                )

            case let .shoppingUpdated(items):
                state.onList = Set(
                    items
                        .filter { !$0.isPurchased }
                        .map { State.listKey($0.name) }
                )
                guard state.isShopRequested else { return .none }
                state.isShopRequested = false
                return afterArrival(cooks: false)

            case .shoppingUnavailable:
                state.isShopRequested = false
                return .none

            case let .mealsUpdated(plans):
                state.isTonightsDinner = plans.contains {
                    $0.date == MealDate.today && $0.recipe?.id == state.recipe.id
                }
                applyEating(&state)
                return .none

            case let .presenceUpdated(range):
                let eating = range.days.first { $0.day == MealDate.today }?.eating ?? 0
                state.eatingTonight = eating > 0 ? eating : nil
                applyEating(&state)
                return .none

            case .goToShoppingTapped:
                return .send(.delegate(.openShoppingList))

            case let .ingredientToggled(index):
                if state.checkedIngredients.contains(index) {
                    state.checkedIngredients.remove(index)
                } else {
                    state.checkedIngredients.insert(index)
                }
                return .none

            case let .servingsStepped(delta):
                guard state.canScale else { return .none }
                state.servings = min(max(state.servings + delta, 1), 40)
                state.servingsTouched = true
                state.servingsFromHome = false
                return .none

            case .beginCookingTapped:
                state.isCooking = true
                state.isDone = false
                state.step = 0
                let attributes = CookingActivityAttributes(
                    recipeTitle: state.recipe.title,
                    themeID: theme.rawValue,
                    localeID: language.explicitLocale?.identifier
                )
                let content = state.cookingActivityState
                return .merge(
                    .run { _ in await cookingActivity.start(attributes, content) },
                    // The activity's buttons come back as actions, so the
                    // screen and the activity never disagree.
                    .run { send in
                        for await command in cookingActivity.commands() {
                            await send(.liveActivityCommand(command))
                        }
                    }
                    .cancellable(id: CancelID.activityCommands, cancelInFlight: true)
                )

            // Tonight is one row per home per day, so this replaces whatever
            // was decided rather than adding to it.
            case .planTonightTapped:
                guard !state.isPlanning, !state.isTonightsDinner else { return .none }
                state.isPlanning = true
                let decision = DinnerDecision(
                    homeID: state.homeID,
                    kind: .cook,
                    recipeID: state.recipe.id
                )
                return .run { send in
                    try await meals.set(decision)
                    await send(.plannedTonight)
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case .plannedTonight:
                state.isPlanning = false
                state.isTonightsDinner = true
                applyEating(&state)
                return .none

            // The ingredient lines go over as written — they are free text, not
            // structured quantities, so "2 cloves garlic" becomes exactly that;
            // at a changed serving count the amounts are the scaled ones. What
            // the cook ticked off is not sent. The server skips anything
            // already outstanding.
            case .addToShoppingTapped:
                guard !state.isAddingToList, !state.recipe.ingredients.isEmpty else { return .none }
                state.isAddingToList = true
                // Asked by hand before the list answered: not a second time.
                state.isShopRequested = false
                let names = state.toBuyIndices.map { state.shoppingName(at: $0) }
                return .run { [recipe = state.recipe, homeID = state.homeID] send in
                    // An Explore recipe is bundled with the app, so its id is
                    // not a `recipes` document id and the mutation's `v.id()`
                    // validator rejects the whole request. Saving it first is
                    // both the fix and what a cook shopping for it wants.
                    var recipeID = recipe.id
                    if recipe.isSample {
                        recipeID = try await recipes.adopt(
                            NewRecipe(
                                title: recipe.title,
                                summary: recipe.summary,
                                ingredients: recipe.ingredients,
                                steps: recipe.steps,
                                tags: recipe.tags,
                                prepTime: recipe.prepTime,
                                cookTime: recipe.cookTime,
                                servings: recipe.servings,
                                difficulty: recipe.difficulty,
                                homeID: homeID
                            )
                        ).id
                    }

                    let added = try await shopping.addFromRecipe(
                        RecipeIngredients(
                            recipeID: recipeID,
                            recipeTitle: recipe.title,
                            names: names,
                            homeID: homeID
                        )
                    )
                    await send(.addedToShopping(added))
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case let .addedToShopping(count):
                state.isAddingToList = false
                state.addedToList = count
                return .run { send in
                    try await clock.sleep(for: .seconds(2))
                    await send(.addConfirmationExpired)
                }
                .cancellable(id: CancelID.addConfirmation, cancelInFlight: true)

            case .addConfirmationExpired:
                state.addedToList = nil
                return .none

            case .quitCookingTapped:
                // Leaving loses the session, so it asks first.
                state.alert = .confirmQuitCooking()
                return .none

            case .alert(.presented(.confirmQuit)), .quitConfirmed, .finishDismissed:
                // A finished cook's activity is already ending on its own
                // (`finishTapped`); one left unfinished goes at once.
                let finished = state.isDone
                state.isCooking = false
                state.isDone = false
                state.timer = StepTimer()
                return .merge(
                    .cancel(id: CancelID.timer),
                    .cancel(id: CancelID.activityCommands),
                    .run { _ in
                        await push.cancelTimer()
                        if !finished { await cookingActivity.end() }
                    }
                )

            // The timer is not reset: it follows the cook to the next step as
            // a pill, because the thing in the oven does not care which step
            // the cook has moved on to.
            case let .stepChanged(step):
                state.step = max(0, min(step, max(state.recipe.steps.count - 1, 0)))
                return syncActivity(state)

            case .nextStepTapped:
                guard !state.isLastStep else { return .send(.finishTapped) }
                return .send(.stepChanged(state.step + 1))

            case .previousStepTapped:
                guard state.step > 0 else { return .none }
                return .send(.stepChanged(state.step - 1))

            case .finishTapped:
                state.isDone = true
                let content = state.cookingActivityState
                return .merge(
                    .cancel(id: CancelID.activityCommands),
                    .run { _ in await cookingActivity.finish(content) }
                )

            // A button outside the app. Each is the action the screen has
            // already: the same rules, the same haptics, the same activity
            // update.
            case let .liveActivityCommand(command):
                guard state.isCooking, !state.isDone else { return .none }
                switch command {
                case .nextStep: return .send(.nextStepTapped)
                case .addMinute: return .send(.timerExtended)
                case .stopTimer: return .send(.timerStopped)
                }

            case let .timerRequested(seconds):
                guard seconds > 0 else { return .none }
                // Asking here rather than at launch: the prompt lands at the
                // moment its purpose is self-evident.
                state.timer = StepTimer()
                state.timer.totalSeconds = seconds
                state.timer.remainingSeconds = seconds
                state.timer.isRunning = true
                state.timer.endsAt = date.now.addingTimeInterval(TimeInterval(seconds))
                state.timer.step = state.step
                return .merge(
                    syncActivity(state),

                    // The on-screen countdown.
                    .run { send in
                        for await _ in clock.timer(interval: .seconds(1)) {
                            await send(.timerTicked)
                        }
                    }
                    .cancellable(id: CancelID.timer, cancelInFlight: true),

                    // And a local notification, because the in-app clock stops
                    // mattering the moment the cook switches away — which is
                    // exactly when a timer earns its keep.
                    .run { [step = state.currentStepText] _ in
                        guard await push.requestAuthorization() else { return }
                        await push.scheduleTimer(seconds, step)
                    }
                )

            case .timerTicked, .sceneBecameActive:
                guard state.timer.isRunning, let endsAt = state.timer.endsAt else { return .none }
                state.timer.remainingSeconds = max(0, Int(ceil(endsAt.timeIntervalSince(date.now))))
                guard state.timer.remainingSeconds <= 0 else { return .none }
                state.timer.remainingSeconds = 0
                state.timer.isRunning = false
                return .concatenate(
                    .cancel(id: CancelID.timer),
                    .send(.timerFinished)
                )

            // The ticker reads `endsAt`, so moving it is all the screen
            // needs; the notification is the one thing that has to be told.
            case .timerExtended:
                // A timer that has rung (or rings this instant) is a fresh
                // minute, not an extension of the past.
                guard state.timer.isRunning, let endsAt = state.timer.endsAt, endsAt > date.now else {
                    return .send(.timerRequested(seconds: 60))
                }
                let newEnd = max(endsAt, date.now).addingTimeInterval(60)
                state.timer.endsAt = newEnd
                state.timer.totalSeconds += 60
                state.timer.remainingSeconds = max(0, Int(ceil(newEnd.timeIntervalSince(date.now))))
                return .merge(
                    syncActivity(state),
                    .run { [seconds = state.timer.remainingSeconds, step = state.currentStepText] _ in
                        guard await push.requestAuthorization() else { return }
                        await push.scheduleTimer(seconds, step)
                    }
                )

            case .timerStopped:
                state.timer = StepTimer()
                return .merge(
                    .cancel(id: CancelID.timer),
                    syncActivity(state),
                    .run { _ in await push.cancelTimer() }
                )

            // The pill says so and the phone taps; no alert over the step.
            // The notification already fired if we were backgrounded; clear
            // it so a returning cook does not see a stale banner.
            case .timerFinished:
                return .merge(
                    syncActivity(state),
                    .run { _ in await push.cancelTimer() }
                )

            case .saveToHomeTapped:
                guard state.canSaveToHome, !state.isSaving else { return .none }
                state.isSaving = true
                let new = NewRecipe(
                    title: state.recipe.title,
                    summary: state.recipe.summary,
                    ingredients: state.recipe.ingredients,
                    steps: state.recipe.steps,
                    tags: state.recipe.tags,
                    prepTime: state.recipe.prepTime,
                    cookTime: state.recipe.cookTime,
                    servings: state.recipe.servings,
                    difficulty: state.recipe.difficulty,
                    homeID: state.homeID,
                    origin: .explore
                )
                return .run { send in
                    _ = try await recipes.adopt(new)
                    await send(.saved)
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case .saved:
                state.isSaving = false
                return .run { _ in await dismiss() }

            case .editTapped:
                guard !state.canSaveToHome else { return .none }
                state.compose = ComposeRecipeFeature.State(homeID: state.homeID, editing: state.recipe)
                return .none

            case let .compose(.presented(.edited(recipe))):
                state.apply(edited: recipe)
                state.compose = nil
                return .none

            case .compose:
                return .none

            // A photo is not an optimistic write: the page keeps the cover it
            // has until the server has the new one, so there is nothing to put
            // back but the spinner.
            case let .coverPhotoPicked(photo):
                guard !state.canSaveToHome, !state.coverBusy else { return .none }
                state.coverBusy = true
                return .run { [id = state.recipe.id, homeID = state.homeID] send in
                    do {
                        await send(.coverPhotoStored(try await recipes.setPhoto(homeID, id, photo)))
                    } catch {
                        await send(.coverFailed(.init(attemptedIcon: nil, endsUpload: true), AppError(error)))
                    }
                }

            case let .coverPhotoStored(stored):
                state.coverBusy = false
                state.recipe.image = stored.image
                state.recipe.imageURL = stored.imageURL
                // A photo chosen after an icon replaces it, as the server does.
                state.recipe.icon = stored.icon
                return .none

            // An icon is: the cover changes at once, and a failure puts it back
            // (unless another pick has replaced it since). Quick picks queue
            // behind each other; the last one wins.
            case let .coverIconPicked(icon):
                guard !state.canSaveToHome else { return .none }
                let previous = state.recipe.icon
                guard previous != icon else { return .none }
                state.recipe.icon = icon
                return .run { [id = state.recipe.id] send in
                    do {
                        _ = try await recipes.update(id, RecipeEdit(icon: .some(icon)))
                    } catch {
                        await send(.coverFailed(
                            .init(attemptedIcon: icon, restoreIcon: .some(previous)), AppError(error)
                        ))
                    }
                }
                .cancellable(id: CancelID.cover, cancelInFlight: true)

            // The icon first, then the photo. Whatever did not land comes back.
            case .coverAutomaticTapped:
                guard !state.canSaveToHome else { return .none }
                let previous = state.cover
                state.recipe.icon = nil
                state.recipe.image = nil
                state.recipe.imageURL = nil
                return .run { [id = state.recipe.id] send in
                    if previous.icon != nil {
                        do {
                            _ = try await recipes.update(id, RecipeEdit(icon: .some(nil)))
                        } catch {
                            // Neither landed.
                            await send(.coverFailed(
                                .init(attemptedIcon: nil, restoreIcon: .some(previous.icon), restorePhoto: previous),
                                AppError(error)
                            ))
                            return
                        }
                    }
                    if previous.imageURL != nil || previous.image != nil {
                        do {
                            _ = try await recipes.removePhoto(id)
                        } catch {
                            // The icon is gone; only the photo comes back.
                            await send(.coverFailed(
                                .init(attemptedIcon: nil, restorePhoto: previous), AppError(error)
                            ))
                        }
                    }
                }
                .cancellable(id: CancelID.cover, cancelInFlight: true)

            case let .coverFailed(failure, error):
                if failure.endsUpload { state.coverBusy = false }
                if let icon = failure.restoreIcon, state.recipe.icon == failure.attemptedIcon {
                    state.recipe.icon = icon
                }
                if let photo = failure.restorePhoto,
                   state.recipe.image == nil, state.recipe.imageURL == nil {
                    state.recipe.image = photo.image
                    state.recipe.imageURL = photo.imageURL
                }
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .deleteTapped:
                let ids = state.duplicateIDs
                return .run { send in
                    try await recipes.removeMany(ids)
                    await send(.deleted)
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            // The recipe is gone: close its screen, wherever it was opened from.
            case .deleted:
                state.isSaving = false
                return .run { [wasCooking = state.isCooking] _ in
                    if wasCooking { await cookingActivity.end() }
                    await dismiss()
                }

            // Every one of these paths used to reset its flag and return, which
            // is why a rejected write looked exactly like a button that did
            // nothing at all.
            case let .failed(error):
                state.isSaving = false
                state.isAddingToList = false
                state.isPlanning = false
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .alert, .delegate:
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
        .ifLet(\.$compose, action: \.compose) { ComposeRecipeFeature() }
    }

    /// Tells the cooking Live Activity what the screen now shows. Called when a
    /// step or a timer changes, never per tick: the clocks on the activity are
    /// the system's.
    private func syncActivity(_ state: State) -> Effect<Action> {
        guard state.isCooking, !state.isDone else { return .none }
        let content = state.cookingActivityState
        return .run { _ in await cookingActivity.update(content) }
    }

    /// Tonight's dinner starts at the number of plates the house asked for,
    /// unless the cook already chose a number.
    private func applyEating(_ state: inout State) {
        guard state.isTonightsDinner, state.canScale, !state.servingsTouched,
              let eating = state.eatingTonight else { return }
        let plates = min(max(eating, 1), 40)
        guard plates != state.servings else {
            state.servingsFromHome = true
            return
        }
        state.servings = plates
        state.servingsFromHome = true
    }
}

extension RecipeDetailFeature.State {
    /// The cover as it is now.
    var cover: RecipeDetailFeature.Cover {
        .init(icon: recipe.icon, image: recipe.image, imageURL: recipe.imageURL)
    }

    /// A saved edit: the page shows the stored recipe, scaled from its own
    /// servings again, with nothing ticked.
    mutating func apply(edited: Recipe) {
        var merged = edited
        // The server's copy carries no bundled-photo fields.
        merged.sampleImage = recipe.sampleImage
        merged.imageCredit = recipe.imageCredit
        recipe = merged
        lines = merged.ingredients.map(IngredientLine.init)
        servings = merged.servings ?? 0
        servingsTouched = false
        servingsFromHome = false
        checkedIngredients = []
    }

    var currentStepText: String {
        recipe.steps.indices.contains(step) ? recipe.steps[step] : ""
    }

    /// What the lock screen and the Dynamic Island show of this cook. The one
    /// timer the screen has is the activity's only one; the activity can carry
    /// two when the screen does.
    var cookingActivityState: CookingActivityAttributes.ContentState {
        let timers: [CookingTimer] = if timer.isActive, let endsAt = timer.endsAt {
            [
                CookingTimer(
                    id: "step-\(timer.step)",
                    label: String(localized: CookingActivityText.timerStep(timer.step + 1, L10n.locale)),
                    endsAt: endsAt,
                    total: TimeInterval(timer.totalSeconds)
                )
            ]
        } else {
            []
        }
        return CookingActivityAttributes.ContentState(
            step: step,
            stepCount: recipe.steps.count,
            stepText: CookingActivityAttributes.ContentState.shortened(currentStepText),
            timers: timers,
            isFinished: isDone
        )
    }
}

extension AlertState where Action == RecipeDetailFeature.Action.Alert {
    static func confirmQuitCooking() -> Self {
        AlertState {
            TextState(String(localized: L10n.recipesCookingQuitAlertTitle))
        } actions: {
            ButtonState(role: .destructive, action: .confirmQuit) {
                TextState(String(localized: L10n.recipesCookingQuitAlertQuitButton))
            }
            ButtonState(role: .cancel) {
                TextState(String(localized: L10n.commonCancel))
            }
        } message: {
            TextState(String(localized: L10n.recipesCookingQuitAlertMessage))
        }
    }
}
