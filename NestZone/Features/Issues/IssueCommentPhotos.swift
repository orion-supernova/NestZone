import SwiftUI

/// What the full-screen viewer was opened on: one note's pictures and the one
/// that was tapped.
struct CommentPhotoViewing: Identifiable, Equatable {
    let entryID: IssueEntryID
    let photos: [IssueCommentPhoto]
    var index: Int
    /// Whether somebody else wrote the note. A report on one's own picture is
    /// refused by the server, so the control is not offered.
    let canReport: Bool

    var id: IssueEntryID { entryID }
}

/// The little pictures under a note on the timeline.
///
/// Thumbnails, the way the board draws a problem's photo: the 320-pixel copy
/// the server stored beside each picture, so a note with four of them costs
/// about eighty kilobytes. A tap opens the whole thing.
struct CommentPhotoRow: View {
    let photos: [IssueCommentPhoto]
    let onOpen: (Int) -> Void

    private static let side: CGFloat = 64

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(photos.enumerated()), id: \.element.id) { position, photo in
                Button { onOpen(position) } label: {
                    RemoteImage(
                        url: URL(string: photo.thumbURL),
                        targetSize: CGSize(width: Self.side, height: Self.side),
                        persistence: .disk
                    )
                    .frame(width: Self.side, height: Self.side)
                    .clipShape(.rect(cornerRadius: 10, style: .continuous))
                    .contentShape(.rect(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(Text(L10n.issueCommentPhotoOf(position + 1, photos.count)))
            }
        }
        .padding(.top, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(L10n.issueCommentPhotoCount(photos.count)))
    }
}

/// The pictures picked for the note being written, above the bar, each with
/// its own remove button.
struct DraftPhotoRow: View {
    let photos: [DraftPhoto]
    let compressing: Int
    let onRemove: (DraftPhoto.ID) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let side: CGFloat = 56

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(photos.enumerated()), id: \.element.id) { position, photo in
                Image(uiImage: photo.preview)
                    .resizable()
                    .scaledToFill()
                    .frame(width: Self.side, height: Self.side)
                    .clipShape(.rect(cornerRadius: 12, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        Button { onRemove(photo.id) } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 20, height: 20)
                                .background(.black.opacity(0.55), in: .circle)
                                // The visible disc is small; the tap is not.
                                .frame(width: 44, height: 44)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.pressable)
                        .offset(x: 12, y: -12)
                        .accessibilityLabel(Text(L10n.issueCommentPhotoRemove(position + 1)))
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text(L10n.issueCommentPhotoOf(position + 1, photos.count)))
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
            }
            ForEach(0..<compressing, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.secondary.opacity(0.15))
                    .frame(width: Self.side, height: Self.side)
                    .overlay { ProgressView().controlSize(.small) }
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 10)
        .animation(reduceMotion ? nil : Motion.spring, value: photos.map(\.id))
    }
}

/// One note's pictures at full size, paged, on black. Report sits in the
/// corner where a problem's own pictures keep it.
struct CommentPhotoViewer: View {
    @State var viewing: CommentPhotoViewing
    let onReport: (IssueEntryID, String) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            TabView(selection: $viewing.index) {
                ForEach(Array(viewing.photos.enumerated()), id: \.element.id) { position, photo in
                    RemoteImage(
                        url: URL(string: photo.url),
                        targetSize: CGSize(width: 1000, height: 1000),
                        contentMode: .fit,
                        persistence: .disk
                    )
                    .tag(position)
                    .accessibilityLabel(Text(L10n.issueCommentPhotoOf(position + 1, viewing.photos.count)))
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()
        }
        .overlay(alignment: .topLeading) {
            control("xmark", label: L10n.commonClose) { dismiss() }
                .padding(12)
        }
        .overlay(alignment: .topTrailing) {
            if viewing.canReport, viewing.photos.indices.contains(viewing.index) {
                control("flag.fill", label: L10n.reportPhoto) {
                    onReport(viewing.entryID, viewing.photos[viewing.index].id)
                    dismiss()
                }
                .padding(12)
            }
        }
        .overlay(alignment: .bottom) {
            if viewing.photos.count > 1 {
                Text(L10n.issueCommentPhotoOf(viewing.index + 1, viewing.photos.count))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.45), in: .capsule)
                    .padding(.bottom, 16)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func control(
        _ symbol: String,
        label: LocalizedStringResource,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(.black.opacity(0.45), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(Text(label))
    }
}
