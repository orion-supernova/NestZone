#if DEBUG
import ComposableArchitecture
import Foundation

/// Where the card keeps what the Lab tells it: the Lab's settings
/// (`CompanionLab`, kept in its own file on this phone). Debug builds only; a
/// Release build has no Lab, and `CompanionFeature.State` answers "nothing is
/// pretended" on its own.
public struct LabSlot: Equatable {
    @Shared var lab: CompanionLab

    init(homeID: HomeID) {
        _lab = Shared(wrappedValue: CompanionLab(), .companionLab(homeID))
    }

    /// What the card is told to pretend it looks like.
    var look: LabLook {
        guard let day = Self.launchDate else { return lab.look }
        var look = lab.look
        look.date = day
        return look
    }

    /// `-nestieLookDate 2027-05-14T21:30`: the scene drawn on that local day
    /// and hour, for store screenshots taken in another season. Like every
    /// pretend day it is only drawn, never written.
    private static let launchDate: Date? = {
        guard let text = UserDefaults.standard.string(forKey: "nestieLookDate") else { return nil }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return format.date(from: text)
    }()

    /// `-nestieLookGrowth 0.8`: how grown the one on show is drawn, for store
    /// screenshots. Only drawn, never written.
    static let launchGrowth: Double? = {
        let growth = UserDefaults.standard.double(forKey: "nestieLookGrowth")
        return growth > 0 ? min(growth, 1) : nil
    }()

    /// The card runs against the pretend house, not the real one.
    var isPretend: Bool { lab.pretend }
    /// How many people live here, when the pretend house says.
    var members: Int? { lab.pretend ? lab.members : nil }

    func wake() {
        guard lab.look.mood?.isQuiet == true else { return }
        $lab.withLock { $0.look.mood = nil }
    }

    func buyAnswered() {
        guard lab.nextBuy != nil else { return }
        $lab.withLock { $0.nextBuy = nil }
    }
}
#endif
