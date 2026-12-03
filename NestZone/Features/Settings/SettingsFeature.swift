import ComposableArchitecture
import Foundation
import UIKit
import UserNotifications

@Reducer
public struct SettingsFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var homeID: HomeID
        public var home: Home?
        public var user: User?
        public var members: IdentifiedArrayOf<User> = []
        /// Every home the user belongs to. Copied down by `AppFeature` from the
        /// single app-wide `homes:listMine` subscription rather than fetched
        /// again here.
        public var homes: IdentifiedArrayOf<Home> = []
        public var didCopyInviteCode = false
        /// Where this device stands with APNs and with the server. Owned by
        /// `AppFeature`, which outlives every tab container, and copied down
        /// here — this screen displays it, and sign-out unregisters it.
        public var pushRegistration: PushRegistration = .none
        public var notificationStatus: UNAuthorizationStatus = .notDetermined
        /// The launch is still restoring the session behind these tabs, so this
        /// device's push token is not known to the server yet and a sign-out
        /// now could not unregister it. Owned by `AppFeature`.
        public var isAwaitingSession = false
        /// A sign-out was confirmed and is on its way: waiting for the restore
        /// (see above) or already running. Draws the row as busy.
        public var isSigningOut = false
        var signOutSent = false
        public var isSendingTestPush = false
        /// The row shows the first eight characters, which is all you need to
        /// pick this device out of a list. Matching one against a backend row,
        /// or pasting it into an APNs request by hand, needs all of it.
        public var isShowingFullPushToken = false
        public var didCopyPushToken = false
        /// The stack shows four avatars and a "+2". Who those people are is a
        /// question the row can answer in place.
        public var isShowingMembers = false
        /// A profile photo is being uploaded or taken off. Drives the spinner
        /// over the avatar, and stops a second change being started on top of
        /// the first.
        public var isUpdatingAvatar = false

        /// The "Delete account" confirmation is up. It is a dialog the view
        /// shows, not an alert from here, because what follows it — Sign in
        /// with Apple — can only be run by a view.
        public var isConfirmingDelete = false
        /// A restore from the NestZone Plus row is running, and what it found.
        public var isRestoringPlus = false
        public var plusRestoreResult: PlusRestoreResult?
        @Shared(.pro) public var pro: ProStatus

        /// A free house that has two people already: asking a third one in
        /// needs Plus. False until the server has answered for this house, so
        /// nothing locks on a guess.
        public var isHouseFull: Bool {
            guard pro.isLoaded, !pro.isPro, let home else { return false }
            return max(home.members.count, members.count) >= Self.freeHouseMembers
        }
        /// What a house without Plus holds (`FREE_HOUSE_MEMBERS` on the server).
        static let freeHouseMembers = 2

        public enum PlusRestoreResult: Equatable, Sendable { case restored, nothing }
        /// Apple has been asked again and the server is deleting the account.
        /// Draws the row as busy and stops a second deletion.
        public var isDeletingAccount = false
        /// Between "Delete" in the dialog and Apple's sheet answering, so a
        /// second tap cannot ask Apple twice.
        public var isAuthorizingDelete = false
        /// A member is being removed from the house. Kept by id, so the row
        /// that asked is the one that goes, whatever the list does meanwhile.
        public var removingMember: UserID?

        /// Where the "check for updates" row stands.
        ///
        /// A button rather than a poll. The answer changes when a build is
        /// approved — a handful of times a year — so an app that watched it
        /// live would hold a socket open for a string that does not move, and
        /// one that checked on every launch would ask Apple a question nobody
        /// had. The server caches its side for six hours on top of that.
        public var updateCheck: UpdateCheck = .idle

        public enum UpdateCheck: Equatable, Sendable {
            case idle
            case checking
            case result(ReleaseCheck)
            /// Somebody else's endpoint was unreachable. Worth saying plainly
            /// on a row somebody pressed on purpose, and not worth an alert.
            case failed
        }

        /// `.denied` can only be undone in Settings.app, so the row becomes a
        /// link there rather than a toggle that would silently do nothing.
        public var notificationsDenied: Bool { notificationStatus == .denied }
        public var notificationsOn: Bool {
            [.authorized, .provisional, .ephemeral].contains(notificationStatus)
        }

        /// The row's whole answer to "can a push land on this phone?", in
        /// words. It used to be the token prefix, its length and the gateway
        /// crammed into one trailing string, which was too long for the slot
        /// and wrapped — and a wrapped trailing value reads as a mistake.
        ///
        /// Permission being granted does not mean iOS ever handed over a token,
        /// and holding a token does not mean the server took it, so all four
        /// states get their own words. A row that says "not registered" when
        /// the truth is "registering" sends people looking for a bug that
        /// resolves itself a second later.
        public var pushStatusLabel: String {
            switch pushRegistration {
            case .none:
                String(localized: L10n.settingsNotificationsNoDevice)
            case .pending:
                String(localized: L10n.settingsNotificationsDevicePending)
            case .registered:
                String(localized: L10n.settingsNotificationsDeviceRegistered)
            case .failed:
                String(localized: L10n.settingsNotificationsDeviceFailed)
            }
        }

        /// Red for anything a push cannot land on, so the row reads at a glance.
        public var pushTokenIsHealthy: Bool { pushRegistration.isRegistered }

        /// The whole token, for the expanded row and the clipboard.
        public var pushTokenFull: String? { pushRegistration.token }

        /// The two facts that decide whether a token can be delivered at all,
        /// shown under the token they describe rather than in a row that has no
        /// space for them.
        public var pushTokenDetail: String? {
            guard let token = pushRegistration.token else { return nil }
            return String(localized: L10n.settingsNotificationsDeviceDetail(
                token.count / 2, APNSEnvironment.current
            ))
        }

        @Shared(.theme) public var theme: AppTheme
        @Shared(.language) public var language: AppLanguage
        @Shared(.includeAdultTitles) public var includeAdultTitles: Bool
        /// For the Calendar row's detail line.
        @Shared(.calendarCopyMode) public var calendarCopyMode: CalendarCopyMode
        /// Whether this house is shared from this phone, for the same row.
        @Shared(.calendarShareChoicesRaw) public var calendarShareChoicesRaw: String
        /// Who this person has blocked, for the Privacy row's count.
        @Shared(.blockedPeople) public var blocked: [BlockedPerson]

        @Presents public var destination: Destination.State?
        @Presents public var alert: AlertState<Action.Alert>?

        /// The Calendar row's value: both directions in one word. Sharing is per
        /// house, so it reads this house's switch.
        public var calendarRowValue: LocalizedStringResource {
            let sharing = CalendarShareChoices.decode(calendarShareChoicesRaw).house(homeID).isOn
            let copying = calendarCopyMode != .off
            switch (sharing, copying) {
            case (false, false): return L10n.calendarCopyOff
            case (true, false): return L10n.calendarRowSharing
            case (false, true): return calendarCopyMode.title
            case (true, true): return L10n.calendarRowOn
            }
        }

        public init(homeID: HomeID, home: Home? = nil, user: User? = nil) {
            self.homeID = homeID
            self.home = home
            self.user = user
        }

        /// Belonging to more than one home turns "Manage Home" into
        /// "Switch Home"; the sheet behind it is the same either way.
        public var hasMultipleHomes: Bool { homes.count > 1 }

        /// Keeps the sheet's copy of the list in step while it is open, so a
        /// home left on another device stops being offered here.
        public mutating func applyHomes(_ homes: IdentifiedArrayOf<Home>) {
            self.homes = homes
            if case var .manageHomes(manage) = destination {
                manage.homes = homes
                destination = .manageHomes(manage)
            }
        }
    }

    @Reducer
    public enum Destination {
        case editName(EditNameFeature)
        case manageHomes(ManageHomesFeature)
        case blockedPeople(BlockedPeopleFeature)
        /// Pushed, not presented: it is a page of Settings.
        case calendar(CalendarSettingsFeature)
        case notifications(NotificationSettingsFeature)
        /// Pushed: how housemates can pay this person.
        case payMe(PaymentProfileFeature)
        case invite(InviteFeature)
        /// Putting this person's Plus on another of their homes.
        case plusCoverage(PlusCoverageFeature)
    }

    public enum Action: BindableAction {
        case task
        case notificationStatusLoaded(UNAuthorizationStatus)
        case notificationsRowTapped
        case sendTestPushTapped
        case testPushFinished(Result<PushResult, AppError>)
        case pushRegistrationChanged(PushRegistration)
        case membersRowTapped
        case deviceRowTapped
        case copyPushTokenTapped
        case pushTokenCopyExpired
        case membersUpdated([User])
        case editNameTapped
        case avatarSelected(PhotoUpload)
        case avatarRemoved
        case avatarUpdated(User)
        /// Carries what it takes to undo the change, which for a removal is the
        /// photo that was taken off. See `AvatarRollback`.
        case avatarUpdateFailed(AppError, restoring: AvatarRollback?)
        case themeSelected(AppTheme)
        case languageSelected(AppLanguage)
        case copyInviteCodeTapped
        /// "Invite someone": the QR code and the link.
        case inviteTapped
        case inviteCodeCopyExpired
        case manageHomesTapped
        case customizeTapped
        case tourTapped
        case previewFirstRunTapped
        case previewPaywallTapped
        case testUpdateSheetTapped
        case testForceUpdateTapped
        case calendarRowTapped
        case payMeRowTapped
        case checkForUpdatesTapped
        case updateCheckFinished(Result<ReleaseCheck, AppError>)
        case openAppStoreTapped(URL)
        case signOutTapped
        case signOutConfirmed
        case deleteAccountTapped
        /// "Delete" was chosen in the dialog and Apple's sheet is on its way.
        /// Nothing else about the deletion can start until it answers.
        case deleteAccountConfirmed
        /// A home Plus does not cover yet, chosen under "Cover another home".
        case plusCoverageHomeTapped(HomeID)
        case plusRestoreTapped
        case plusRestoreFinished(Result<Bool, AppError>)
        /// Apple answered the fresh sign-in the deletion asks for. The code is
        /// what lets the server revoke the Apple token; without one the account
        /// is still deleted.
        case deleteAccountAuthorized(code: String?)
        /// Apple's sheet was refused or failed. Backing out is silent.
        case deleteAccountAuthorizationFailed(AppError)
        case deleteAccountFinished(Result<Bool, AppError>)
        case removeMemberTapped(User)
        case blockMemberTapped(User)
        case blockMemberFailed(BlockedPerson, AppError)
        case blockedPeopleTapped
        case memberRemoved
        /// Carries what it takes to undo the removal: who went, and where they
        /// stood in the list.
        case removeMemberFailed(AppError, restoring: User, at: Int)
        /// The restore behind the tabs has answered (or has nothing to
        /// answer with), so a sign-out that was waiting for it can go.
        case sessionReady
        case binding(BindingAction<State>)
        case destination(PresentationAction<Destination.Action>)
        case alert(PresentationAction<Alert>)
        case delegate(Delegate)

        public enum Alert: Equatable {
            case confirmSignOut
            case confirmRemoveMember(UserID)
            case confirmBlockMember(UserID)
        }

        @CasePathable
        public enum Delegate: Equatable {
            case homeSwitched(HomeID)
            case languageChanged(AppLanguage)
            case notificationsEnabled
            /// Customize belongs to the tab bar, not to Settings, so the tab
            /// container opens it — over this sheet.
            case customizeTapped
            /// "Take the tour": the tab bar plays the intro again over this sheet.
            case tourRequested
            /// The owner's "Preview the first run": the tab bar plays the whole
            /// first run over this sheet, without making or joining a home.
            case previewFirstRunRequested
            /// Dev-only: open the real onboarding paywall directly even if Plus is active.
            case previewPaywallRequested
            /// Dev-only: preview the optional or forced update sheet.
            case testUpdateRequested(forced: Bool)
            /// The sign-out finished. Raised so the root ends the session
            /// itself, rather than relying on the SDK announcing it: the SDK
            /// says nothing the root will act on while the launch is still
            /// restoring.
            case signedOut
            /// A Calendar setting that decides what is copied into the person's
            /// calendars moved; the tab bar's mirror syncs again.
            case calendarSettingsChanged
            /// "Sync now" on the Calendar page: the tab bar's passes run once.
            case calendarSyncRequested
            #if DEBUG
            /// The Nestie Lab belongs to the companion, which `MainFeature`
            /// owns: it brings Today forward and opens the Lab there.
            case nestieLabRequested
            #endif
        }

        #if DEBUG
        case nestieLabTapped
        #endif
    }

    private enum CancelID { case members, copyReset, pushTokenCopyReset }

    @Dependency(\.homes) var homes
    @Dependency(\.purchases) var purchases
    @Dependency(\.pro) var proClient
    @Dependency(\.auth) var auth
    @Dependency(\.users) var usersClient
    @Dependency(\.continuousClock) var clock
    @Dependency(\.pasteboard) var pasteboard
    @Dependency(\.push) var push
    @Dependency(\.devices) var devices
    @Dependency(\.openURL) var openURL
    @Dependency(\.notificationPrefs) var notificationPrefs
    @Dependency(\.inbox) var inbox
    @Dependency(\.moderation) var moderation

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .task:
                return .merge(
                    .run { [homeID = state.homeID] send in
                        for try await members in homes.members(homeID) {
                            await send(.membersUpdated(members))
                        }
                    } catch: { _, _ in
                        // A membership list that fails to load is not worth an
                        // alert on a settings screen; the section stays empty.
                    }
                    .cancellable(id: CancelID.members, cancelInFlight: true),

                    .run { send in
                        await send(.notificationStatusLoaded(push.authorizationStatus()))
                    }
                )

            case let .notificationStatusLoaded(status):
                state.notificationStatus = status
                return .none

            case .notificationsRowTapped:
                state.destination = .notifications(
                    NotificationSettingsFeature.State(status: state.notificationStatus)
                )
                return .none

            case let .destination(.presented(.notifications(.delegate(.statusChanged(status))))):
                state.notificationStatus = status
                return .none

            case .destination(.presented(.notifications(.delegate(.enabled)))):
                return .send(.delegate(.notificationsEnabled))

            // The page sends its edits 400 ms after the last tap, and closing
            // it before then would cancel that. Whatever was not yet sent goes
            // from here, which outlives the page.
            case .destination(.dismiss):
                guard case let .notifications(page)? = state.destination, let unsent = page.unsent else {
                    return .none
                }
                return .run { _ in _ = try? await notificationPrefs.set(unsent) }

            case .checkForUpdatesTapped:
                guard state.updateCheck != .checking else { return .none }
                state.updateCheck = .checking
                return .run { send in
                    await send(.updateCheckFinished(Result {
                        try await inbox.latestRelease()
                    }.mapError { AppError($0) }))
                }

            case let .updateCheckFinished(.success(check)):
                state.updateCheck = .result(check)
                return .none

            case let .updateCheckFinished(.failure(error)):
                // Not an alert. Somebody pressed a button out of curiosity and
                // a third-party endpoint did not answer; the row says so and
                // offers the tap again, which is the whole remedy.
                state.updateCheck = error.isSilent ? .idle : .failed
                return .none

            case let .openAppStoreTapped(url):
                return .run { _ in await openURL(url) }

            case .sendTestPushTapped:
                guard !state.isSendingTestPush else { return .none }
                state.isSendingTestPush = true
                return .run { send in
                    await send(.testPushFinished(
                        Result { try await devices.sendTestToSelf() }
                            .mapError(AppError.init)
                    ))
                }

            // The whole point of this button is to answer "can you reach my
            // phone?", so every answer but yes has to be said out loud. It used
            // to swallow the error and stop the spinner, which looks identical
            // to a push that was sent and simply never arrived.
            case let .testPushFinished(result):
                state.isSendingTestPush = false
                switch result {
                case let .success(push) where push.sent == 0:
                    // APNs accepted nothing. Either no device is registered
                    // against this account or every token it had is dead — and
                    // `dropped` says which, so the copy can be specific.
                    state.alert = .failure(.validation(String(
                        localized: push.dropped > 0
                            ? L10n.settingsNotificationsTestDropped
                            : L10n.settingsNotificationsTestNoDevices
                    )))
                case .success:
                    break
                case let .failure(error):
                    state.alert = .failure(error)
                }
                return .none

            case let .pushRegistrationChanged(registration):
                state.pushRegistration = registration
                return .none

            case .membersRowTapped:
                guard !state.members.isEmpty else { return .none }
                state.isShowingMembers.toggle()
                return .none

            case .deviceRowTapped:
                // Nothing to expand to when there is no token; the row is
                // already saying everything it knows.
                guard state.pushRegistration.token != nil else { return .none }
                state.isShowingFullPushToken.toggle()
                return .none

            case .copyPushTokenTapped:
                guard let token = state.pushRegistration.token else { return .none }
                pasteboard.copy(token)
                state.didCopyPushToken = true
                return .run { send in
                    try await clock.sleep(for: .seconds(2))
                    await send(.pushTokenCopyExpired)
                }
                // Its own id: copying a token must not cut short the invite
                // code's confirmation, or either one's tick vanishes early.
                .cancellable(id: CancelID.pushTokenCopyReset, cancelInFlight: true)

            case .pushTokenCopyExpired:
                state.didCopyPushToken = false
                return .none

            case let .membersUpdated(members):
                state.members = IdentifiedArray(uniqueElements: members)
                return .none

            case .editNameTapped:
                state.destination = .editName(
                    EditNameFeature.State(name: state.user?.name ?? "")
                )
                return .none

            // Two writes, one after the other: the bytes go straight to
            // storage over a signed URL, and only the id it answers with
            // reaches a mutation.
            //
            // Nothing is changed in state on the way out, which is the one
            // place this feature departs from the app's optimistic rule — and
            // it departs because it cannot comply. An optimistic write puts the
            // final value in immediately, and the final value here is a URL
            // only the server can mint. So the photo the user just cropped is
            // held by `AvatarPickerButton`, which has the bitmap anyway, and
            // shown until this lands. Removal below *can* comply, and does.
            case let .avatarSelected(upload):
                guard !state.isUpdatingAvatar else { return .none }
                state.isUpdatingAvatar = true
                return .run { send in
                    let storageID = try await usersClient.uploadAvatar(upload)
                    await send(.avatarUpdated(try await usersClient.setAvatar(storageID)))
                } catch: { error, send in
                    await send(.avatarUpdateFailed(AppError(error), restoring: nil))
                }

            case .avatarRemoved:
                guard !state.isUpdatingAvatar, let user = state.user,
                      user.avatar != nil || user.avatarURL != nil
                else { return .none }

                // Read before clearing. A refused write changed nothing on the
                // server, so no push is coming to put the face back — the
                // failure has to carry it.
                let rollback = AvatarRollback(storageID: user.avatar, url: user.avatarURL)
                state.user?.avatar = nil
                state.user?.avatarURL = nil
                state.isUpdatingAvatar = true
                return .run { send in
                    await send(.avatarUpdated(try await usersClient.setAvatar(nil)))
                } catch: { error, send in
                    await send(.avatarUpdateFailed(AppError(error), restoring: rollback))
                }

            // Applied here rather than left to the `users:me` push, so the
            // spinner and the new photo appear in the same frame. The push
            // arrives moments later carrying the same document and is dropped
            // as a duplicate.
            case let .avatarUpdated(user):
                state.isUpdatingAvatar = false
                state.user = user
                return .none

            case let .avatarUpdateFailed(error, rollback):
                state.isUpdatingAvatar = false
                if let rollback {
                    state.user?.avatar = rollback.storageID
                    state.user?.avatarURL = rollback.url
                }
                state.alert = .failure(error)
                return .none

            case let .themeSelected(theme):
                state.$theme.withLock { $0 = theme }
                return .none

            case let .languageSelected(language):
                state.$language.withLock { $0 = language }
                return .send(.delegate(.languageChanged(language)))

            case .inviteTapped:
                guard let home = state.home else { return .none }
                state.destination = .invite(InviteFeature.State(
                    homeID: home.id, homeName: home.name, isHouseFull: state.isHouseFull
                ))
                return .none

            case .copyInviteCodeTapped:
                guard let code = state.home?.inviteCode else { return .none }
                pasteboard.copy(code)
                state.didCopyInviteCode = true
                return .run { send in
                    try await clock.sleep(for: .seconds(2))
                    await send(.inviteCodeCopyExpired)
                }
                .cancellable(id: CancelID.copyReset, cancelInFlight: true)

            case .inviteCodeCopyExpired:
                state.didCopyInviteCode = false
                return .none

            case .customizeTapped:
                return .send(.delegate(.customizeTapped))

            case .tourTapped:
                return .send(.delegate(.tourRequested))

            case .previewFirstRunTapped:
                return .send(.delegate(.previewFirstRunRequested))

            case .previewPaywallTapped:
                return .send(.delegate(.previewPaywallRequested))

            case .testUpdateSheetTapped:
                return .send(.delegate(.testUpdateRequested(forced: false)))

            case .testForceUpdateTapped:
                return .send(.delegate(.testUpdateRequested(forced: true)))

            case .payMeRowTapped:
                state.destination = .payMe(PaymentProfileFeature.State())
                return .none

            case .destination(.presented(.payMe(.delegate(.saved)))):
                state.destination = nil
                return .none

            case .calendarRowTapped:
                state.destination = .calendar(CalendarSettingsFeature.State(homeID: state.homeID, members: Array(state.members)))
                return .none

            case .destination(.presented(.calendar(.delegate(.changed)))):
                return .send(.delegate(.calendarSettingsChanged))

            case .destination(.presented(.calendar(.delegate(.syncRequested)))):
                return .send(.delegate(.calendarSyncRequested))

            case .manageHomesTapped:
                state.destination = .manageHomes(
                    ManageHomesFeature.State(homes: state.homes, currentHomeID: state.homeID)
                )
                return .none

            // Switching rebuilds the tab container around the new home, which
            // takes this screen with it — so the sheet is dismissed first.
            case let .destination(.presented(.manageHomes(.delegate(.switchRequested(id))))):
                state.destination = nil
                return .send(.delegate(.homeSwitched(id)))

            case .destination(.presented(.manageHomes(.delegate(.dismissRequested)))):
                state.destination = nil
                return .none

            case .signOutTapped:
                state.alert = .confirmSignOut()
                return .none

            case .alert(.presented(.confirmSignOut)), .signOutConfirmed:
                state.isSigningOut = true
                // Before the restore has answered this device's token has not
                // been registered, so there is nothing to unregister, and a
                // sign-out now would leave it receiving the household's
                // notifications. Wait: `AppFeature` sends `.sessionReady` when
                // the restore has answered. If the restore ends in a refusal
                // the tabs go and there is nothing to unregister.
                guard !state.isAwaitingSession else { return .none }
                return signOut(&state)

            case .sessionReady:
                guard state.isSigningOut, !state.isAwaitingSession else { return .none }
                return signOut(&state)

            case let .plusCoverageHomeTapped(id):
                guard let home = state.homes[id: id] else { return .none }
                state.destination = .plusCoverage(PlusCoverageFeature.State(
                    homeID: id,
                    houseName: home.name,
                    homeNames: Dictionary(state.homes.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
                ))
                return .none

            case .destination(.presented(.plusCoverage(.delegate(.finished)))):
                // The child's own timer, which dies with the sheet, so this
                // only ever closes the coverage sheet.
                if case .plusCoverage? = state.destination { state.destination = nil }
                return .none

            case .plusRestoreTapped:
                guard !state.isRestoringPlus else { return .none }
                state.isRestoringPlus = true
                state.plusRestoreResult = nil
                return .run { send in
                    await send(.plusRestoreFinished(Result {
                        try await purchases.restore()
                        return try await proClient.refresh().active
                    }.mapError(AppError.init)))
                }

            case let .plusRestoreFinished(.success(active)):
                state.isRestoringPlus = false
                state.plusRestoreResult = active ? .restored : .nothing
                return .none

            case let .plusRestoreFinished(.failure(error)):
                state.isRestoringPlus = false
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .deleteAccountTapped:
                guard !state.isDeletingAccount, !state.isAuthorizingDelete else { return .none }
                state.isConfirmingDelete = true
                return .none

            case .deleteAccountConfirmed:
                state.isAuthorizingDelete = true
                return .none

            case let .deleteAccountAuthorized(code):
                state.isAuthorizingDelete = false
                guard !state.isDeletingAccount else { return .none }
                state.isDeletingAccount = true
                return .run { send in
                    await send(.deleteAccountFinished(Result {
                        try await auth.deleteAccount(code)
                        return true
                    }.mapError { AppError($0) }))
                }

            case let .deleteAccountAuthorizationFailed(error):
                state.isAuthorizingDelete = false
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            // The account is gone and so is the session, so this ends where a
            // sign-out ends: the root drops the tabs.
            case .deleteAccountFinished(.success):
                state.isDeletingAccount = false
                return .send(.delegate(.signedOut))

            // The server no longer knew who was asking: the deletion had
            // already gone through (its answer was lost, or a second request
            // followed the first), so this ends as a sign-out does.
            case let .deleteAccountFinished(.failure(error)) where error.meansSessionIsGone:
                state.isDeletingAccount = false
                return .send(.delegate(.signedOut))

            // A refused deletion changed nothing on the server, so there is
            // nothing to put back but the row.
            case let .deleteAccountFinished(.failure(error)):
                state.isDeletingAccount = false
                state.alert = .failure(error)
                return .none

            case let .removeMemberTapped(user):
                state.alert = .confirmRemoveMember(user)
                return .none

            // Blocking is quiet and one person's: you stop seeing them, and a
            // 1:1 between you closes. Asked first, because it is easy to hit
            // from a menu and is not obvious how to undo (it is: Settings).
            case let .blockMemberTapped(user):
                state.alert = AlertState {
                    TextState(String(localized: L10n.chatBlockTitle(user.displayName)))
                } actions: {
                    ButtonState(role: .destructive, action: .confirmBlockMember(user.id)) {
                        TextState(String(localized: L10n.chatBlockConfirm))
                    }
                    ButtonState(role: .cancel) {
                        TextState(String(localized: L10n.commonCancel))
                    }
                } message: {
                    TextState(String(localized: L10n.chatBlockMessage))
                }
                return .none

            case let .alert(.presented(.confirmBlockMember(userID))):
                guard let user = state.members[id: userID] else { return .none }
                let person = BlockedPerson(id: userID, name: user.displayName, avatarURL: user.avatarURL)
                state.$blocked.withLock { people in
                    if !people.contains(where: { $0.id == userID }) { people.insert(person, at: 0) }
                }
                return .run { _ in
                    try await moderation.block(userID)
                } catch: { error, send in
                    await send(.blockMemberFailed(person, AppError(error)))
                }

            case let .blockMemberFailed(person, error):
                // Nothing was blocked, so no push is coming to say so.
                state.$blocked.withLock { $0.removeAll { $0.id == person.id } }
                guard !error.isSilent else { return .none }
                state.alert = .failure(error)
                return .none

            case .blockedPeopleTapped:
                state.destination = .blockedPeople(BlockedPeopleFeature.State())
                return .none

            case let .alert(.presented(.confirmRemoveMember(userID))):
                guard state.removingMember == nil,
                      let index = state.members.index(id: userID),
                      let user = state.members[id: userID],
                      userID != state.user?.id
                else { return .none }
                // Out of the list at once; the push confirms it. A write that
                // fails changed nothing, so no push is coming to bring them
                // back: the failure carries the person and their place.
                state.removingMember = userID
                state.members.remove(id: userID)
                return .run { [homeID = state.homeID] send in
                    try await homes.removeMember(homeID, userID)
                    await send(.memberRemoved)
                } catch: { error, send in
                    await send(.removeMemberFailed(AppError(error), restoring: user, at: index))
                }

            case .memberRemoved:
                state.removingMember = nil
                return .none

            case let .removeMemberFailed(error, user, index):
                state.removingMember = nil
                if state.members[id: user.id] == nil {
                    state.members.insert(user, at: min(index, state.members.count))
                }
                state.alert = .failure(error)
                return .none

            #if DEBUG
            case .nestieLabTapped:
                return .send(.delegate(.nestieLabRequested))
            #endif

            case .destination(.presented(.editName(.finished))):
                state.destination = nil
                return .none

            case .binding, .destination, .alert, .delegate:
                return .none
            }
        }
        .ifLet(\.$destination, action: \.destination)
        .ifLet(\.$alert, action: \.alert)
    }
}

extension SettingsFeature {
    /// Signs out, once. Deliberately `token` and not "the token the server told
    /// us it took": an earlier launch may have registered this same token
    /// successfully, and skipping the unregister because *this* launch could not
    /// confirm it leaves the device receiving a household's notifications after
    /// leaving it.
    fileprivate func signOut(_ state: inout State) -> Effect<Action> {
        guard !state.signOutSent else { return .none }
        state.signOutSent = true
        return .run { [token = state.pushRegistration.token] send in
            await auth.signOut(token)
            await send(.delegate(.signedOut))
        }
    }
}

extension AlertState where Action == SettingsFeature.Action.Alert {
    static func confirmSignOut() -> Self {
        AlertState {
            TextState(String(localized: L10n.settingsLogoutButtonTitle))
        } actions: {
            ButtonState(role: .destructive, action: .confirmSignOut) {
                TextState(String(localized: L10n.settingsLogoutButtonTitle))
            }
            ButtonState(role: .cancel) {
                TextState(String(localized: L10n.commonCancel))
            }
        } message: {
            TextState(String(localized: L10n.settingsLogoutConfirmMessage))
        }
    }
}

extension AlertState where Action == SettingsFeature.Action.Alert {
    /// Names the person, so a tap meant for another row cannot remove them
    /// unseen, and says what stays.
    static func confirmRemoveMember(_ user: User) -> Self {
        let name = user.displayName
        return AlertState {
            TextState(String(localized: L10n.settingsRemoveMemberTitle(name)))
        } actions: {
            ButtonState(role: .destructive, action: .confirmRemoveMember(user.id)) {
                TextState(String(localized: L10n.settingsRemoveMemberButton))
            }
            ButtonState(role: .cancel) {
                TextState(String(localized: L10n.commonCancel))
            }
        } message: {
            TextState(String(localized: L10n.settingsRemoveMemberMessage(name)))
        }
    }
}

/// Renaming yourself.
///
/// This exists because Apple hands over a display name only on a user's very
/// first authorization. Anyone who had already authorized NestZone before the
/// name was captured has none, and without this there is no way to set one.
@Reducer
public struct EditNameFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var name: String
        public var isSubmitting = false
        public var inlineError: String?

        public init(name: String) { self.name = name }

        public var canSubmit: Bool {
            !isSubmitting && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    public enum Action: Equatable, BindableAction {
        case submitTapped
        case failed(AppError)
        case finished
        case binding(BindingAction<State>)
    }

    @Dependency(\.auth) var auth

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .submitTapped:
                guard state.canSubmit else { return .none }
                state.isSubmitting = true
                state.inlineError = nil
                return .run { [name = state.name] send in
                    try await auth.updateDisplayName(name)
                    // No refetch: `currentUser` is a live `users:me`
                    // subscription, so the new name arrives on its own.
                    await send(.finished)
                } catch: { error, send in
                    await send(.failed(AppError(error)))
                }

            case let .failed(error):
                state.isSubmitting = false
                state.inlineError = error.errorDescription
                return .none

            case .finished, .binding:
                return .none
            }
        }
    }
}

// Navigation state is `Equatable` so parent states compare cleanly;
// declared here rather than via the deprecated `@Reducer(state:)` argument.
extension SettingsFeature.Destination.State: Equatable {}
