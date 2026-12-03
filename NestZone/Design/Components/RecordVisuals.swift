import SwiftUI

// What the house's records look like: the glyph and the words for each kind of
// thing, how long a warranty has left, how often a job comes round.

extension AssetKind {
    var title: LocalizedStringResource {
        switch self {
        case .appliance: L10n.recKindAppliance
        case .fixture: L10n.recKindFixture
        case .system: L10n.recKindSystem
        case .other: L10n.recKindOther
        }
    }

    var symbol: String {
        switch self {
        case .appliance: "washer.fill"
        case .fixture: "lightbulb.fill"
        case .system: "gearshape.2.fill"
        case .other: "shippingbox.fill"
        }
    }
}

extension ContactRole {
    var title: LocalizedStringResource {
        switch self {
        case .plumber: L10n.recRolePlumber
        case .electrician: L10n.recRoleElectrician
        case .landlord: L10n.recRoleLandlord
        case .handyman: L10n.recRoleHandyman
        case .cleaner: L10n.recRoleCleaner
        case .other: L10n.recRoleOther
        }
    }

    var symbol: String {
        switch self {
        case .plumber: "drop.fill"
        case .electrician: "bolt.fill"
        case .landlord: "key.fill"
        case .handyman: "hammer.fill"
        case .cleaner: "sparkles"
        case .other: "person.fill"
        }
    }
}

extension EveryUnit {
    /// "day", "week"... for the picker next to the number.
    func title(count: Int) -> LocalizedStringResource {
        switch self {
        case .day: L10n.recUnitDay(count)
        case .week: L10n.recUnitWeek(count)
        case .month: L10n.recUnitMonth(count)
        case .year: L10n.recUnitYear(count)
        }
    }
}

extension Repeat {
    /// "Every 3 months", "Every week".
    var summary: LocalizedStringResource {
        switch unit {
        case .day: L10n.recEveryDay(n)
        case .week: L10n.recEveryWeek(n)
        case .month: L10n.recEveryMonth(n)
        case .year: L10n.recEveryYear(n)
        }
    }
}

extension WarrantyStatus {
    /// The chip's words: "2 months left", "Expired". Nothing without one.
    var label: LocalizedStringResource? {
        switch self {
        case .none: nil
        case .expired: L10n.recWarrantyExpired
        case let .covered(days):
            if days <= 0 { L10n.recWarrantyToday }
            else if days < 60 { L10n.recWarrantyDaysLeft(days) }
            else if days < 730 { L10n.recWarrantyMonthsLeft(max(2, Int((Double(days) / 30.4).rounded()))) }
            else { L10n.recWarrantyYearsLeft(Int((Double(days) / 365.25).rounded())) }
        }
    }

    var tint: Color {
        switch self {
        case .none: Palette.textSecondary
        case .expired: Palette.danger
        case let .covered(days): days <= 30 ? Palette.warning : Palette.success
        }
    }

    var symbol: String {
        switch self {
        case .none: "shield"
        case .expired: "shield.slash.fill"
        case .covered: "checkmark.shield.fill"
        }
    }
}

/// The warranty as a small capsule, or nothing when there is none.
struct WarrantyChip: View {
    let until: Timestamp?

    var body: some View {
        let status = WarrantyStatus(until: until)
        if let label = status.label {
            Badge(String(localized: label), tint: status.tint, symbol: status.symbol)
        }
    }
}

/// Five stars, filled up to the rating. Read-only unless given a binding.
struct StarRating: View {
    let rating: Int?
    var onSelect: ((Int?) -> Void)?

    /// This person's own taps, for the haptic: never the model's value.
    @State private var taps = 0

    var body: some View {
        HStack(spacing: onSelect == nil ? 2 : 6) {
            ForEach(1...5, id: \.self) { star in
                let filled = star <= (rating ?? 0)
                if let onSelect {
                    Button {
                        // Tapping the star you already chose takes the rating off.
                        taps += 1
                        onSelect(rating == star ? nil : star)
                    } label: {
                        Image(systemName: filled ? "star.fill" : "star")
                            .font(.title3)
                            .foregroundStyle(filled ? Palette.statTasks : Palette.accessory)
                            .frame(minWidth: Metrics.minTapTarget / 1.4, minHeight: Metrics.minTapTarget)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(L10n.recStarsLabel(star)))
                    .accessibilityAddTraits(star == rating ? .isSelected : [])
                } else {
                    Image(systemName: filled ? "star.fill" : "star")
                        .font(.caption2)
                        .foregroundStyle(filled ? Palette.statTasks : Palette.accessory)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: taps)
        .accessibilityElement(children: onSelect == nil ? .ignore : .contain)
        .accessibilityLabel(onSelect == nil ? Text(L10n.recRatingValue(rating ?? 0)) : Text(verbatim: ""))
    }
}
