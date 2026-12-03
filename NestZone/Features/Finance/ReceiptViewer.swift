import SwiftUI

/// A receipt at full size, paged, on black. Report sits in the corner where a
/// problem's own pictures keep it; the one who may remove it sees that instead.
struct ReceiptViewer: View {
    let photos: [ReceiptPhoto]
    @State var index: Int
    let me: UserID?
    let canRemove: (ReceiptPhoto) -> Bool
    let onReport: (String) -> Void
    let onRemove: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    init(
        photos: [ReceiptPhoto],
        index: Int,
        me: UserID?,
        canRemove: @escaping (ReceiptPhoto) -> Bool,
        onReport: @escaping (String) -> Void,
        onRemove: @escaping (String) -> Void
    ) {
        self.photos = photos
        _index = State(initialValue: index)
        self.me = me
        self.canRemove = canRemove
        self.onReport = onReport
        self.onRemove = onRemove
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(Array(photos.enumerated()), id: \.element.id) { position, photo in
                    ZoomablePhoto(url: photo.url.flatMap(URL.init(string:)))
                    .tag(position)
                    .accessibilityLabel(Text(L10n.mpReceiptOf(position + 1, photos.count)))
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()
        }
        .overlay(alignment: .topLeading) {
            control("xmark", label: L10n.commonClose) { dismiss() }.padding(12)
        }
        .overlay(alignment: .topTrailing) {
            if photos.indices.contains(index) {
                let photo = photos[index]
                if photo.uploadedBy != me {
                    control("flag.fill", label: L10n.reportPhoto) { onReport(photo.id) }.padding(12)
                } else if canRemove(photo) {
                    control("trash", label: L10n.commonRemove) { onRemove(photo.id) }.padding(12)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if photos.count > 1 {
                Text(L10n.mpReceiptOf(index + 1, photos.count))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.45), in: .capsule)
                    .padding(.bottom, 16)
            }
        }
        .onChange(of: photos.count) { _, count in if count == 0 { dismiss() } }
        .preferredColorScheme(.dark)
    }

    private func control(_ symbol: String, label: LocalizedStringResource, action: @escaping () -> Void) -> some View {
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

/// One receipt that can be pinched and double-tapped. Panning is only taken
/// while zoomed in, so a swipe at normal size still pages to the next receipt.
private struct ZoomablePhoto: View {
    let url: URL?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scale: CGFloat = 1
    @State private var settled: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var settledOffset: CGSize = .zero

    var body: some View {
        RemoteImage(
            url: url,
            targetSize: CGSize(width: 1200, height: 1600),
            contentMode: .fit,
            persistence: .disk
        )
        .scaleEffect(scale)
        .offset(offset)
        .gesture(
            MagnifyGesture()
                .onChanged { scale = min(max(settled * $0.magnification, 1), 5) }
                .onEnded { _ in
                    settled = scale
                    if scale <= 1 { reset() }
                }
        )
        .simultaneousGesture(
            DragGesture()
                .onChanged { drag in
                    guard scale > 1 else { return }
                    offset = CGSize(
                        width: settledOffset.width + drag.translation.width,
                        height: settledOffset.height + drag.translation.height
                    )
                }
                .onEnded { _ in settledOffset = offset }
        )
        .onTapGesture(count: 2) {
            withAnimation(reduceMotion ? nil : Motion.spring) {
                if scale > 1 { reset() } else { scale = 2.5; settled = 2.5 }
            }
        }
        .accessibilityAddTraits(.isImage)
    }

    private func reset() {
        scale = 1; settled = 1; offset = .zero; settledOffset = .zero
    }
}
