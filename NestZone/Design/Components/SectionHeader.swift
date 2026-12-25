import SwiftUI

/// A titled section divider. Every screen used to hand-roll this with a
/// different font, weight and padding; this is the one version.
public struct SectionHeader<Trailing: View>: View {
    private let title: LocalizedStringResource
    private let subtitle: LocalizedStringResource?
    private let symbol: String?
    private let trailing: Trailing

    public init(
        _ title: LocalizedStringResource,
        subtitle: LocalizedStringResource? = nil,
        symbol: String? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.symbol = symbol
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondaryText)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .modifier(HeadingFont())
                if let subtitle {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondaryText)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

extension SectionHeader where Trailing == EmptyView {
    public init(
        _ title: LocalizedStringResource,
        subtitle: LocalizedStringResource? = nil,
        symbol: String? = nil
    ) {
        self.init(title, subtitle: subtitle, symbol: symbol) { EmptyView() }
    }
}

/// A section heading's type: the display voice in a place, the system's in the
/// plain look.
private struct HeadingFont: ViewModifier {
    @LivePlace private var place

    @ViewBuilder
    func body(content: Content) -> some View {
        if place != nil {
            content.displayFont(.title3)
        } else {
            content.font(.title3.weight(.semibold))
        }
    }
}
