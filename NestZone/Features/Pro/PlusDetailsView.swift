import SwiftUI

/// Everything Plus includes, and what a house without it keeps.
///
/// A plain page of facts, pushed onto the paywall's stack and onto Settings'
/// (never a sheet over either, so the paywall is never lost): glass cards on
/// the Backdrop, one row per feature that VoiceOver reads as a single
/// element. It animates nothing and holds no state; the page reads what it is
/// handed, so it is the same for a free house and a Plus one.
struct PlusDetailsView: View {
    let status: ProStatus
    let homeNames: [HomeID: String]
    /// Only these features' lines, for the page a screen's "Includes Plus
    /// extras" mark opens (`PlusExtrasSheet`); `nil` is the whole page.
    var features: Set<ProFeature>?
    /// The screen those features are on ("Calendar"), named in the heading
    /// so the page says whose extras these are.
    var screen: LocalizedStringResource?
    /// That whole screen is Plus.
    var isWhole = false

    @Environment(\.theme) private var theme

    private static let freeRows: [(symbol: String, text: LocalizedStringResource)] = [
        ("book.closed.fill", L10n.plusFreeReadable),
        ("calendar", L10n.plusFreeCalendar),
        ("checklist", L10n.plusFreeTasks),
        ("note.text", L10n.plusFreeNotes),
        ("fork.knife", L10n.plusFreeRecipes),
        ("popcorn.fill", L10n.plusFreeMovies),
        ("leaf.fill", L10n.plusFreeNestie),
    ]

    /// The groups to draw: all of them, or the rows of the named features.
    private var groups: [PlusDetailGroup] {
        guard let features else { return PlusDetail.groups }
        return PlusDetail.groups.compactMap { group in
            let kept = group.details.filter { features.contains($0.feature) }
            return kept.isEmpty ? nil : PlusDetailGroup(title: group.title, details: kept)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
                if features == nil { hero.appear(0) } else { compactHero; key }

                ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                    section(group).appear(index + 1)
                }
                if features == nil {
                    free.appear(groups.count + 1)
                } else {
                    seeEverything.appear(groups.count + 1)
                }
            }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.vertical, Metrics.stackSpacing)
        }
        .background { OnboardingWash(page: .start) }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle(Text(features != nil ? pageTitle : L10n.plusDetailsTitle))
        .navigationBarTitleDisplayMode(.inline)
    }

    /// "Plus in Calendar", or the plain title when no screen was named.
    private var pageTitle: LocalizedStringResource {
        screen.map { L10n.plusExtrasTitle(String(localized: $0)) } ?? L10n.plusDetailsTitle
    }

    /// From one screen's extras to the whole of Plus, on the same stack.
    private var seeEverything: some View {
        NavigationLink {
            PlusDetailsView(status: status, homeNames: homeNames)
        } label: {
            HStack(spacing: 12) {
                PlusBrandTile(size: 32)
                Text(L10n.plusSeeEverything)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondaryText)
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
            .glassCard(cornerRadius: Metrics.tightRadius)
        }
        .buttonStyle(.pressable)
    }

    private var hero: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(OnboardingStyle.violet.glow).frame(width: 260, height: 260)
                PlusBrandTile(size: 84)
                    .shadow(color: Palette.heroShadow, radius: 18, y: 10)
                heroPill("calendar.badge.clock", Palette.hotPink, L10n.tabBarCalendar, x: -96, y: -46)
                heroPill("dollarsign.circle.fill", Palette.indigo, L10n.tabBarFinance, x: 98, y: -36)
                heroPill("wrench.adjustable.fill", Palette.eventOutdoor, L10n.tabBarProblems, x: -92, y: 50)
                heroPill("bubble.left.and.bubble.right.fill", Palette.cyan, L10n.tabBarMessages, x: 94, y: 54)
            }
            .frame(height: 170)
            .accessibilityHidden(true)

            PlusLockup(tileSize: nil, font: .system(.title3, design: .rounded, weight: .bold))
            Text(L10n.plusDetailsTitle)
                .font(.system(.title, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(L10n.plusDetailsSubtitle)
                .font(.subheadline)
                .foregroundStyle(.secondaryText)
                .multilineTextAlignment(.center)
            // Whose Plus covers this house, when it is on.
            if status.isLoaded, let line = status.carriedByLine {
                Text(line)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondaryText)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// What the marks beside a screen's name mean, this screen's own first and
    /// the others under it.
    private var key: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isWhole { keyAll; keySome } else { keySome; keyAll }
            if !status.isPro {
                keyRow(L10n.plusKeyLocked, isThisOne: false) {
                    Image(systemName: PlusStyle.lockedSymbol).font(.footnote.weight(.bold)).foregroundStyle(.secondaryText)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: Metrics.tightRadius)
    }

    private var keyAll: some View {
        keyRow(L10n.plusKeyAll, isThisOne: isWhole) { PlusTag() }
    }

    private var keySome: some View {
        keyRow(L10n.plusKeySome, isThisOne: !isWhole) { PlusExtrasMark(style: .title3, isSuperscript: false) }
    }

    private func keyRow(_ text: LocalizedStringResource, isThisOne: Bool, @ViewBuilder mark: () -> some View) -> some View {
        HStack(spacing: 12) {
            mark().frame(minWidth: 48)
            Text(text)
                .font(.subheadline.weight(isThisOne ? .semibold : .regular))
                .foregroundStyle(isThisOne ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondaryText))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    /// The page for one screen's extras: the lockup and the line, no brand art.
    private var compactHero: some View {
        VStack(spacing: 10) {
            PlusLockup(tileSize: nil, font: .system(.title3, design: .rounded, weight: .bold))
            Text(pageTitle)
                .font(.system(.title, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            if let screen {
                Text(isWhole ? L10n.plusWholeSubtitle(String(localized: screen)) : L10n.plusExtrasSubtitle(String(localized: screen)))
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
                    .multilineTextAlignment(.center)
            }
            if status.isLoaded, let line = status.carriedByLine {
                Text(line)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondaryText)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func heroPill(
        _ symbol: String, _ tint: Color, _ title: LocalizedStringResource,
        x: CGFloat, y: CGFloat
    ) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text(title).foregroundStyle(.primary)
        }
        .font(.system(.caption, design: .rounded, weight: .bold))
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
        .shadow(color: Palette.heroShadow, radius: 10, y: 6)
        .offset(x: x, y: y)
    }

    private func section(_ group: PlusDetailGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(group.title)
                .groupLabel()
                .accessibilityAddTraits(.isHeader)
            GlassCard {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(group.details) { detail in
                        row(detail)
                    }
                }
            }
        }
    }

    private func row(_ detail: PlusDetail) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: detail.symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(detail.tint)
                .frame(width: 36, height: 36)
                .background(detail.tint.opacity(0.16), in: .rect(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(detail.title).font(.subheadline.weight(.semibold))
                Text(detail.text)
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                if detail.feature == .multipleHomes, let line = status.coverageLine(homeNames: homeNames) {
                    Text(line)
                        .font(.footnote)
                        .foregroundStyle(.secondaryText)
                        .padding(.top, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var free: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.plusFreeTitle)
                .groupLabel()
                .accessibilityAddTraits(.isHeader)
            GlassCard {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Self.freeRows.indices, id: \.self) { index in
                        let row = Self.freeRows[index]
                        HStack(alignment: .center, spacing: 12) {
                            Image(systemName: row.symbol)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Palette.success)
                                .frame(width: 32, height: 32)
                                .background(Palette.success.opacity(0.14), in: .rect(cornerRadius: 9, style: .continuous))
                                .accessibilityHidden(true)
                            Text(row.text).font(.subheadline)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
}
