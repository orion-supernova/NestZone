import PhotosUI
import SwiftUI
import UIKit

// What every sheet of the house's records shares: the cancel and save bar, the
// inline refusal, and the row of pictures with its picker.

/// Cancel and save, with the keyboard put away first, for the reason the
/// problem composer's bar does it: a focused field writes its binding once more
/// as it resigns, and that write has to land while the sheet still exists.
struct RecordSheetToolbar: ToolbarContent {
    let isSubmitting: Bool
    let canSubmit: Bool
    let title: LocalizedStringResource
    let onSubmit: () -> Void
    let onCancel: () -> Void

    private func endEditing() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil
        )
    }

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(role: .cancel) {
                endEditing()
                onCancel()
            } label: {
                Text(L10n.commonCancel)
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button {
                endEditing()
                onSubmit()
            } label: {
                if isSubmitting {
                    ProgressView().controlSize(.small)
                } else {
                    Text(title).bold()
                }
            }
            .disabled(!canSubmit)
            .sensoryFeedback(.impact(weight: .medium), trigger: isSubmitting) { was, now in
                !was && now
            }
        }
    }
}

struct RecordInlineError: View {
    let message: String

    var body: some View {
        Label { Text(message) } icon: { Image(systemName: "exclamationmark.circle.fill") }
            .font(.footnote)
            .foregroundStyle(Palette.dangerText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(.opacity.combined(with: .offset(y: -4)))
    }
}

/// A card with a caption above its content, the shape every record form uses.
struct RecordField<Content: View>: View {
    let title: LocalizedStringResource
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondaryText)
            content
        }
    }
}

/// Pictures chosen but not yet sent, and the way to add more.
struct PhotoShelf: View {
    let photos: [IssuePhotoUpload]
    let room: Int
    let isPreparing: Bool
    let onPicked: ([Data]) -> Void
    let onRemove: (Int) -> Void

    @State private var picked: [PhotosPickerItem] = []
    @Environment(\.theme) private var theme

    var body: some View {
        // Read out here: `PhotosPicker`'s label closure is `@Sendable`.
        let accent = theme.accent
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(Array(photos.enumerated()), id: \.offset) { index, photo in
                    ShelfThumbnail(data: photo.thumbnail.data)
                            .overlay(alignment: .topTrailing) {
                                Button { onRemove(index) } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 20, height: 20)
                                        .background(.black.opacity(0.55), in: .circle)
                                        .contentShape(.circle)
                                }
                                .buttonStyle(.plain)
                                .padding(4)
                                .accessibilityLabel(Text(L10n.issuesPhotoRemove))
                            }
                            .transition(.scale.combined(with: .opacity))
                }
                if room > 0 {
                    PhotosPicker(
                        selection: $picked,
                        maxSelectionCount: room,
                        matching: .images,
                        photoLibrary: .shared()
                    ) {
                        VStack(spacing: 5) {
                            if isPreparing {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "camera.fill").font(.body)
                            }
                            Text(L10n.issuesAddPhoto).font(.caption)
                        }
                        .foregroundStyle(accent)
                        .frame(width: 84, height: 84)
                        .contentShape(.rect)
                    }
                    .glassCard(cornerRadius: Metrics.tightRadius)
                    .disabled(isPreparing)
                }
            }
            .padding(.horizontal, 1)
        }
        .scrollIndicators(.hidden)
        .animation(Motion.spring, value: photos.count)
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task {
                var loaded: [Data] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        loaded.append(data)
                    }
                }
                onPicked(loaded)
            }
        }
    }
}

/// One picked picture, decoded once when it arrives (and again only if the
/// bytes change), not on every pass of the shelf's body.
private struct ShelfThumbnail: View {
    let data: Data
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Color.clear
            }
        }
        .frame(width: 84, height: 84)
        .clipShape(.rect(cornerRadius: Metrics.tightRadius, style: .continuous))
        .task(id: data) { image = UIImage(data: data) }
    }
}

/// Opens each picked image off the main actor and hands back the encoded pair.
enum RecordPhotos {
    static func encode(_ images: [Data], room: Int) -> [IssuePhotoUpload] {
        images.prefix(room).compactMap(IssuePhoto.encode)
    }
}
