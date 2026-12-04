import SwiftUI

/// "Photo: Author · Wikimedia Commons · CC BY 4.0, cropped": the author and
/// the source link to the photo's page and the licence to its deed, which is
/// what the licences ask for. VoiceOver reads it as a sentence.
struct PhotoCreditText: View {
    private let text: AttributedString
    private let spoken: String

    init(_ credit: ImageCredit) {
        var line = AttributedString(String(localized: L10n.recipePhotoCreditPrefix) + " ")
        func piece(_ value: String, link: URL?) -> AttributedString {
            var part = AttributedString(value)
            if let link {
                part.link = link
                part.underlineStyle = .single
            }
            return part
        }
        var parts: [AttributedString] = []
        if !credit.author.isEmpty { parts.append(piece(credit.author, link: credit.url)) }
        if !credit.source.isEmpty {
            parts.append(piece(credit.source, link: credit.author.isEmpty ? credit.url : nil))
        }
        if !credit.license.isEmpty { parts.append(piece(credit.license, link: credit.licenseURL)) }
        for (index, part) in parts.enumerated() {
            if index > 0 { line += AttributedString(" · ") }
            line += part
        }
        if credit.asksForChangeNote {
            line += AttributedString(", " + String(localized: L10n.recipePhotoCreditCropped))
        }
        text = line
        spoken = String(localized: L10n.recipePhotoCreditPrefix) + " "
            + [credit.author, credit.source, credit.license].filter { !$0.isEmpty }.joined(separator: ", ")
            + (credit.asksForChangeNote ? ", " + String(localized: L10n.recipePhotoCreditCropped) : "")
    }

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondaryText)
            .tint(.secondary)
            .accessibilityLabel(Text(verbatim: spoken))
            .accessibilityHint(Text(L10n.recipePhotoCreditHint))
    }
}

#if DEBUG
/// Settings → Developer → Recipe photos: every bundled photo, as it is drawn,
/// with its credit. Debug only, so its title is literal; the credit people
/// read is the line under each photo on the recipe's page.
struct RecipePhotoCreditsView: View {
    @State private var credits: [(asset: String, title: String, credit: ImageCredit)] = []

    var body: some View {
        List {
            Section {
                ForEach(credits, id: \.asset) { item in
                    HStack(alignment: .top, spacing: 12) {
                        BundledPhotoView(asset: item.asset, size: Self.thumb) {
                            Rectangle().fill(.quaternary)
                        }
                        .frame(width: Self.thumb.width, height: Self.thumb.height)
                        .clipShape(.rect(cornerRadius: 10, style: .continuous))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: item.title)
                                .font(.subheadline.weight(.medium))
                            PhotoCreditText(item.credit)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } footer: {
                Text(L10n.recipePhotosFooter)
            }
        }
        .navigationTitle(Text(verbatim: "Recipe photos"))
        .navigationBarTitleDisplayMode(.inline)
        .task { credits = BundledPhotos.credits() }
    }

    private static let thumb = CGSize(width: 72, height: 72)
}
#endif
