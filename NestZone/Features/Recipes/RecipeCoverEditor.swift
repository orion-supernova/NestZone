import PhotosUI
import SwiftUI

/// The cover's way in: tap the picture and choose between a photo, an icon and
/// the automatic one. A menu, the way a system app offers "add a photo", with
/// each row's own glyph so it says what it does before it is read.
///
/// This owns choosing and preparing (view work that dies with the screen).
/// The caller owns the writes, because a write needs a rollback and rollbacks
/// belong in a reducer: `onPhoto`, `onIcon` and `onAutomatic` are how it hears.
struct RecipeCoverEditor<Cover: View>: View {
    let hasPhoto: Bool
    let hasIcon: Bool
    let isBusy: Bool
    let onPhoto: (PhotoUpload) -> Void
    let onIcon: (String) -> Void
    let onAutomatic: () -> Void
    @ViewBuilder let label: Cover

    @State private var isPickerPresented = false
    @State private var isCameraPresented = false
    @State private var isChoosingIcon = false
    @State private var isUnreadable = false
    @State private var picked: PhotosPickerItem?
    @State private var captured: Data?
    @State private var photoTaps = 0

    var body: some View {
        Menu {
            if CameraPicker.isAvailable {
                Button { isCameraPresented = true } label: {
                    Label { Text(L10n.recipeCoverTakePhoto) } icon: { Image(systemName: "camera") }
                }
            }
            Button { isPickerPresented = true } label: {
                Label { Text(L10n.recipeCoverChoosePhoto) } icon: { Image(systemName: "photo.on.rectangle") }
            }
            Button { isChoosingIcon = true } label: {
                Label { Text(L10n.recipeCoverChooseIcon) } icon: { Image(systemName: "face.smiling") }
            }
            if hasPhoto || hasIcon {
                Divider()
                Button(role: .destructive, action: onAutomatic) {
                    Label { Text(L10n.recipeCoverAutomatic) } icon: { Image(systemName: "wand.and.stars") }
                }
            }
        } label: {
            label
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .accessibilityLabel(Text(L10n.recipeCoverChange))
        .photosPicker(
            isPresented: $isPickerPresented,
            selection: $picked,
            matching: .images,
            photoLibrary: .shared()
        )
        .fullScreenCover(isPresented: $isCameraPresented, onDismiss: prepareCaptured) {
            CameraPicker(onCaptured: { captured = $0 }, device: .rear)
                .ignoresSafeArea()
        }
        .sheet(isPresented: $isChoosingIcon) {
            RecipeIconSheet { onIcon($0) }
        }
        .alert(Text(L10n.commonErrorTitle), isPresented: $isUnreadable) {
            Button(role: .cancel) {} label: { Text(L10n.commonOkButton) }
        } message: {
            Text(L10n.recipeCoverUnreadable)
        }
        .task(id: picked) { await loadPicked() }
    }

    private func prepareCaptured() {
        guard let data = captured else { return }
        captured = nil
        Task { await prepare(data) }
    }

    private func loadPicked() async {
        guard let picked else { return }
        defer { self.picked = nil }
        do {
            guard let data = try await picked.loadTransferable(type: Data.self) else {
                isUnreadable = true
                return
            }
            await prepare(data)
        } catch is CancellationError {
            // The view went away, or another photo was picked.
        } catch {
            isUnreadable = true
        }
    }

    /// Decoding and squeezing a twelve-megapixel photo is not the main
    /// thread's work.
    private func prepare(_ data: Data) async {
        let upload = await Task.detached(priority: .userInitiated) { () -> PhotoUpload? in
            guard let image = AvatarPhoto.upright(data, maxEdge: 1600) else { return nil }
            return PhotoCompressor.compress(image, plan: RecipePhoto.plan)?.upload
        }.value
        guard let upload else {
            isUnreadable = true
            return
        }
        onPhoto(upload)
    }
}

/// ~48 food emoji to put on a cover. A table, never built in a body.
private enum RecipeIcons {
    static let all: [String] = [
        "🍳", "🥞", "🧇", "🥐", "🥣", "🍞", "🥪", "🍔",
        "🍕", "🌮", "🌯", "🥙", "🧆", "🥗", "🍲", "🥘",
        "🍝", "🍜", "🍛", "🍚", "🍣", "🍤", "🐟", "🍗",
        "🍖", "🥩", "🌭", "🍟", "🥔", "🫘", "🥟", "🧀",
        "🥓", "🥕", "🥦", "🥑", "🍅", "🌶️", "🍋", "🍓",
        "🍰", "🧁", "🍪", "🍩", "🍮", "🍨", "🥤", "☕",
    ]
}

/// The icon grid.
struct RecipeIconSheet: View {
    let choose: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var taps = 0

    private let columns = [GridItem(.adaptive(minimum: 56), spacing: 10)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(RecipeIcons.all, id: \.self) { emoji in
                        Button {
                            taps += 1
                            choose(emoji)
                            dismiss()
                        } label: {
                            Text(verbatim: emoji)
                                .font(.system(size: 34))
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .glassCard(cornerRadius: Metrics.tightRadius, interactive: true)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: emoji))
                    }
                }
                .padding(Metrics.screenPadding)
            }
            .background(Backdrop(tint: theme.accent))
            .navigationTitle(Text(L10n.recipeCoverChooseIcon))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() } label: { Text(L10n.commonCancel) }
                }
            }
            .sensoryFeedback(.selection, trigger: taps)
        }
        .presentationDetents([.medium, .large])
    }
}
