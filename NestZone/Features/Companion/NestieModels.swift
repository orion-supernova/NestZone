import ComposableArchitecture
import Foundation
import SwiftUI

// The small values behind the immersive Nestie: the three ways to care for it,
// how big it is on this phone, who drops by, and what the house did a moment
// ago. All of it is plain data, so the rules can be tested without a screen.

// MARK: - Care

/// The three wishes. The server counts one care a day whichever it is; the act
/// only records what was done.
public enum CareAct: String, CaseIterable, Codable, Sendable {
    case nourish, delight, cuddle
}

/// When an act was last done, and by whom.
public struct CareMark: Codable, Equatable, Hashable, Sendable {
    public var act: CareAct
    public var at: Date
    public var userID: UserID?

    public init(act: CareAct, at: Date, userID: UserID?) {
        self.act = act
        self.at = at
        self.userID = userID
    }
}

/// Which words and which tools: a plant drinks, a pet eats, and an egg (or a
/// baby still in its bundle) is kept warm.
public enum CareFamily: Equatable, Sendable {
    case plant, pet, egg

    public init(species: Species?, isUndecided: Bool, stage: Int) {
        if isUndecided || species?.isPet != true {
            self = .plant
        } else {
            self = stage <= 1 ? .egg : .pet
        }
    }

    public func title(_ act: CareAct) -> LocalizedStringResource {
        switch (self, act) {
        case (.plant, .nourish): L10n.companionWater
        case (.plant, .delight): L10n.nestieLight
        case (.plant, .cuddle): L10n.nestieSayHello
        case (.pet, .nourish): L10n.nestieFeed
        case (.pet, .delight): L10n.nestiePlay
        case (.pet, .cuddle), (.egg, .cuddle): L10n.nestieStroke
        case (.egg, .nourish): L10n.nestieWarm
        case (.egg, .delight): L10n.nestieSing
        }
    }

    public func symbol(_ act: CareAct) -> String {
        switch (self, act) {
        case (.plant, .nourish): "drop.fill"
        case (.plant, .delight): "sun.max.fill"
        case (.plant, .cuddle): "hand.wave.fill"
        case (.pet, .nourish): "fork.knife"
        case (.pet, .delight): "volleyball.fill"
        case (.pet, .cuddle), (.egg, .cuddle): "heart.fill"
        case (.egg, .nourish): "lamp.desk.fill"
        case (.egg, .delight): "music.note"
        }
    }

    /// What the hold asks for.
    public var holdTitle: LocalizedStringResource {
        switch self {
        case .plant: L10n.nestieHoldPour
        case .pet: L10n.nestieHoldFill
        case .egg: L10n.nestieHoldWarm
        }
    }

    /// The pour in one tap, which VoiceOver, Switch Control and Voice Control
    /// reach as they reach any button.
    public var justFeed: LocalizedStringResource {
        switch self {
        case .plant: L10n.nestieJustWater
        case .pet: L10n.nestieJustFeed
        case .egg: L10n.nestieJustWarm
        }
    }
}

/// How a hold ended. None of it is sent or counted: a clumsy pour is only
/// funny, and a perfect one gets nothing but a nicer word.
public enum PourOutcome: Equatable, Sendable {
    case little, justRight, soggy

    /// Held this long, nothing has poured: the tap was a tap.
    public static let flows: Double = 0.18
    /// The sweet spot, and how long the meter takes to fill, in seconds.
    public static let sweet: ClosedRange<Double> = 1.2...1.9
    public static let full: Double = 2.6

    public init?(held seconds: Double) {
        guard seconds >= Self.flows else { return nil }
        self = seconds < Self.sweet.lowerBound ? .little : Self.sweet.contains(seconds) ? .justRight : .soggy
    }

    public func words(_ family: CareFamily) -> LocalizedStringResource {
        switch (self, family) {
        case (.little, _): L10n.nestiePourLittle
        case (.justRight, _): L10n.nestiePourRight
        case (.soggy, .plant): L10n.nestiePourSoggy
        case (.soggy, .pet): L10n.nestiePourBigBowl
        case (.soggy, .egg): L10n.nestiePourCosy
        }
    }
}

// MARK: - How big, on this phone

/// Nestie on Today: the live window at full size, a shorter one, or none.
public enum NestieSize: String, CaseIterable, Identifiable, Codable, Sendable {
    case big, small, off

    public var id: String { rawValue }

    public var title: LocalizedStringResource {
        switch self {
        case .big: L10n.nestieSizeBig
        case .small: L10n.nestieSizeSmall
        case .off: L10n.nestieSizeOff
        }
    }

    /// The window's height for a container this tall, or `nil` when there is
    /// no window. Big is a little over half the screen on every phone, and
    /// something urgent no longer takes it back: Nestie is what Today opens on,
    /// and the urgent line sits right under her. At the accessibility sizes the
    /// words come first.
    public func height(container: CGFloat, urgent: Bool, accessibility: Bool) -> CGFloat? {
        guard self != .off else { return nil }
        var share: CGFloat = self == .small ? 0.34 : 0.55
        if accessibility { share = self == .small ? 0.28 : 0.30 }
        return (container * share).rounded()
    }

    /// Sky and wall above the 360 the painters draw, so the companion sits
    /// under the bar rather than behind it. A short window gives almost none:
    /// its height is all the companion has.
    public static func headroom(height: CGFloat, container: CGFloat, top: CGFloat) -> CGFloat {
        height >= container * 0.38 ? max(top - 44, 20) : 24
    }
}

extension ColorScheme {
    /// How the companion's sky is lit at this hour, for words laid over it.
    static func ofSky(at date: Date) -> ColorScheme {
        SceneFrame.dayness(Double(Calendar.current.component(.hour, from: date))) > 0.5 ? .light : .dark
    }
}

/// Where the camera stands in Today's window, worked out once for each window
/// size so that all of Nestie, crown to pot, is in the clear: under the bar
/// and the holiday chip, and above the name and the button. A short window has
/// no room for a row under the pot, so it stands Nestie between the two, a
/// little to the right of the name.
struct NestieFraming: Equatable {
    /// Sky above the 360 units the painters draw, points.
    var headroom: CGFloat
    /// Floor below them.
    var footroom: CGFloat
    /// How far right of the middle Nestie stands.
    var shift: CGFloat

    static func isCompact(height: CGFloat, accessibility: Bool) -> Bool { height < 300 && !accessibility }

    /// How much of the window's height Nestie aims to fill.
    static let fill: CGFloat = 0.62

    /// `barFoot` is where the navigation bar ends; the sky runs on above it.
    /// `foot` is how tall the name and the button really are, where they stack.
    /// `subject` is how tall she stands now, in scene units above the floor
    /// (`NestieSubject`): the camera closes in on a seedling and steps back as
    /// it grows. Without it the camera frames the tallest of the kind.
    init(
        size: CGSize, barFoot: CGFloat, isPet: Bool, showsChip: Bool, accessibility: Bool, foot: CGFloat = 0,
        subject: Double? = nil, ground: CGFloat? = nil
    ) {
        let compact = Self.isCompact(height: size.height, accessibility: accessibility)
        // The wave covers the last `WaveEdge.depth`; above it, a row for the
        // name and the button (taller when they stack).
        footroom = ground ?? (compact ? WaveEdge.depth + 2 : accessibility ? max(130, foot) : 70)
        // The middle of the bar is empty over the window, so a leaf may come
        // up into its lower edge.
        let top = barFoot + (showsChip ? 34 : -8)
        // How far down the 360 the tallest of the kind begins.
        let crown: CGFloat = isPet ? 120 : 52
        let room = max(size.height - footroom - top, 40)
        var scale = min(room / (SceneSpace.height - crown), size.width / 300)
        if let subject, !accessibility {
            // Zoomed past the old frame, the top of the 360 goes above the
            // window (a negative headroom), which the painters allow for. Never
            // so close that less than 250 units are across: the pots on the
            // sill stay in the picture.
            let under = CGFloat(SceneSpace.height - SceneSpace.floor)
            scale = min(size.height * Self.fill / CGFloat(subject), room / (CGFloat(subject) + under), size.width / 250)
        }
        headroom = size.height - footroom - SceneSpace.height * scale
        shift = compact ? 24 : 0
    }
}

/// Every house's size, by house id, on this phone. Like the dock's setting it
/// is how a person wants their phone to look, so no server is involved and one
/// person's choice never hides Nestie from the others.
public struct NestieSizes: Equatable, Sendable, RawRepresentable {
    private var byHome: [String: NestieSize] = [:]

    public init() {}

    public init?(rawValue: String) {
        guard let data = rawValue.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String: String].self, from: data) else { return nil }
        byHome = decoded.compactMapValues(NestieSize.init(rawValue:))
    }

    public var rawValue: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(byHome.mapValues(\.rawValue))).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    public subscript(home: HomeID) -> NestieSize {
        get {
            #if DEBUG || MEASURE
            // `-nestieSize small` (or big, off), for a screenshot of a state
            // that otherwise needs a trip through Customize.
            if let raw = UserDefaults.standard.string(forKey: "nestieSize"), let forced = NestieSize(rawValue: raw) { return forced }
            #endif
            return byHome[home.rawValue] ?? .big
        }
        set { byHome[home.rawValue] = newValue == .big ? nil : newValue }
    }
}

extension SharedKey where Self == AppStorageKey<NestieSizes>.Default {
    static var nestieSizes: Self { Self[.appStorage("appNestieSizes"), default: NestieSizes()] }
}

/// When this phone last looked at each house, in seconds since 1970, so the
/// "while you were out" line knows where to start.
extension SharedKey where Self == AppStorageKey<String>.Default {
    static var nestieLastLooked: Self { Self[.appStorage("appNestieLastLooked"), default: ""] }
}

enum LastLooked {
    static func read(_ raw: String, home: HomeID) -> Date? {
        table(raw)[home.rawValue].map(Date.init(timeIntervalSince1970:))
    }

    static func write(_ date: Date, home: HomeID, into raw: String) -> String {
        var table = table(raw)
        table[home.rawValue] = date.timeIntervalSince1970.rounded(.down)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(table)).flatMap { String(data: $0, encoding: .utf8) } ?? raw
    }

    private static func table(_ raw: String) -> [String: Double] {
        raw.data(using: .utf8).flatMap { try? JSONDecoder().decode([String: Double].self, from: $0) } ?? [:]
    }
}

// MARK: - Visitors

/// Somebody dropping by, as the server scheduled it. It gives nothing.
public struct NestieVisit: Equatable, Hashable, Sendable {
    /// The server's id for who: one this build doesn't know draws nothing.
    public var id: String
    public var from: Date
    public var until: Date
    /// For the drawing: where it lands and which way it looks.
    public var seed: UInt32

    public init(id: String, from: Date, until: Date, seed: UInt32) {
        self.id = id
        self.from = from
        self.until = until
        self.seed = seed
    }

    public func isHere(at date: Date) -> Bool { date >= from && date < until }
}

/// The visitors this build draws.
public enum Visitor: String, CaseIterable, Sendable {
    case butterfly, ladybird, bumblebee, snail, robin, firefly
}
