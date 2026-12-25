import ComposableArchitecture
import PhotosUI
import SwiftUI

/// The full-screen scanner: the camera in a plum room, then the review.
struct ScanView: View {
    @Bindable var store: StoreOf<ScanFeature>

    var body: some View {
        // A stack, not a group: the task below must live across both steps.
        ZStack {
            if store.step == .review {
                ScanReviewView(store: store)
                    .transition(.opacity)
            } else {
                ScanCameraStage(store: store)
                    .transition(.opacity)
                    // A camera is dark in either appearance.
                    .environment(\.colorScheme, .dark)
            }
        }
        .animation(Motion.fade, value: store.step == .review)
        .task { await store.send(.task).finish() }
        .interactiveDismissDisabled(store.isSaving)
    }
}

private struct ScanCameraStage: View {
    @Bindable var store: StoreOf<ScanFeature>

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var camera = ScanCamera()
    @State private var availability = ScanCamera.Availability.asking
    @State private var picked: PhotosPickerItem?
    @State private var shots = 0
    @State private var isTaking = false

    private var isReading: Bool { store.step == .reading }

    private var column: some View {
        VStack(spacing: 16) {
            header
            viewfinder
                .frame(
                    maxWidth: .infinity,
                    minHeight: typeSize.isAccessibilitySize ? 280 : nil,
                    maxHeight: .infinity
                )
            hint
            controls
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    var body: some View {
        ZStack {
            // At the large text sizes nothing fits one screen: it scrolls.
            if typeSize.isAccessibilitySize {
                ScrollView { column }
            } else {
                column
            }
        }
        .background(ScanPaper.ink, ignoresSafeAreaEdges: .all)
        .foregroundStyle(.white)
        .sensoryFeedback(.impact(weight: .medium), trigger: shots)
        .task(id: scenePhase == .active && !isReading) {
            guard scenePhase == .active, !isReading else {
                camera.stop()
                return
            }
            availability = await camera.start()
        }
        .onDisappear { camera.stop() }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    store.send(.pictureTaken(data))
                }
                picked = nil
            }
        }
    }

    @ViewBuilder
    private var header: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 10) {
                closeButton
                kindSwitch
                    .frame(maxWidth: .infinity)
            }
            .padding(.top, 6)
        } else {
            ZStack {
                kindSwitch
                HStack {
                    closeButton
                    Spacer()
                }
            }
            .padding(.top, 6)
        }
    }

    private var kindSwitch: some View {
        HStack(spacing: 4) {
            ForEach(ScanParser.Kind.allCases, id: \.self) { kind in
                let chosen = store.kind == kind
                Button { store.send(.kindSelected(kind)) } label: {
                    Text(kind == .receipt ? L10n.scanReceipt : L10n.scanBill)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(chosen ? ScanPaper.ink : .white)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 38)
                        .background(chosen ? ScanPaper.yellow : .clear, in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.pressable)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .padding(4)
        .background(ScanPaper.raised, in: .capsule)
        .disabled(isReading)
        .animation(Motion.spring, value: store.kind)
    }

    private var closeButton: some View {
        Button { store.send(.closeTapped) } label: {
            Image(systemName: "xmark")
                .font(.title3.weight(.bold))
                .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(Text(L10n.commonCancel))
    }

    private var viewfinder: some View {
        ZStack {
            ScanPaper.wood
            if isReading, let data = store.picture {
                ScanPicture(data: data, contentMode: .fit)
            } else if availability == .ready {
                ScanPreview(session: camera.session)
                    .accessibilityHidden(true)
            } else {
                standIn
            }
            ScanPaper.Corners()
                .stroke(ScanPaper.yellow, style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            if isReading, !reduceMotion {
                ScanSweep()
            }
        }
        .clipShape(.rect(cornerRadius: 30, style: .continuous))
    }

    /// Where the camera would be: the paper it is waiting for, and why.
    private var standIn: some View {
        VStack(spacing: 18) {
            // At large text the art gives way to the words.
            if !typeSize.isAccessibilitySize {
                PaperSlip()
                    .fill(ScanPaper.sheet)
                    .frame(width: 130, height: 180)
                    .overlay {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(0..<6, id: \.self) { line in
                                Capsule()
                                    .fill(ScanPaper.ink.opacity(line == 0 ? 0.9 : 0.35))
                                    .frame(width: [64, 92, 78, 98, 70, 56][line], height: line == 0 ? 8 : 5)
                            }
                        }
                    }
                    .rotationEffect(.degrees(-4))
                    .accessibilityHidden(true)
            }
            if availability == .missing {
                Text(L10n.scanNoCamera)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.center)
            } else if availability == .denied {
                Text(L10n.scanCameraDenied)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.center)
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    Text(L10n.scanOpenSettings)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(ScanPaper.ink)
                        .padding(.horizontal, 18)
                        .frame(minHeight: Metrics.minTapTarget)
                        .background(ScanPaper.yellow, in: .capsule)
                }
                .buttonStyle(.pressable)
            }
        }
        .padding(24)
    }

    private var hint: some View {
        VStack(spacing: 2) {
            Text(isReading ? L10n.scanReading : store.kind == .receipt ? L10n.scanFitReceipt : L10n.scanFitBill)
                .font(.subheadline.weight(.semibold))
                .contentTransition(.opacity)
            Text(L10n.scanOnPhone)
                .font(.caption)
                .opacity(0.72)
        }
        .multilineTextAlignment(.center)
        .animation(Motion.fade, value: isReading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var controls: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            PhotosPicker(selection: $picked, matching: .images) {
                ScanSideLabel(title: L10n.scanFromPhotos)
            }
            .buttonStyle(.pressable)
            .frame(maxWidth: .infinity)

            if availability == .ready || availability == .asking {
                Button {
                    shots += 1
                    isTaking = true
                    Task {
                        let data = await camera.take()
                        isTaking = false
                        if let data { store.send(.pictureTaken(data)) }
                    }
                } label: {
                    Circle()
                        .fill(ScanPaper.shutter)
                        .padding(9)
                        .overlay { Circle().strokeBorder(.white, lineWidth: 4) }
                        .frame(width: 80, height: 80)
                        .contentShape(.circle)
                }
                .buttonStyle(.pressableQuiet)
                .disabled(availability != .ready || isTaking)
                .accessibilityLabel(Text(L10n.scanTake))
            }

            Button { store.send(.typeItTapped) } label: { ScanSideLabel(title: L10n.scanTypeIt) }
                .buttonStyle(.pressable)
                .frame(maxWidth: .infinity)
        }
        .disabled(isReading)
        .opacity(isReading ? 0.4 : 1)
        .frame(minHeight: 84)
    }
}

/// A plum pill beside the shutter.
private struct ScanSideLabel: View {
    let title: LocalizedStringResource

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 48)
            .background(ScanPaper.raised, in: .capsule)
            .contentShape(.capsule)
    }
}

/// The picture being read, decoded once off the main thread.
struct ScanPicture: View {
    let data: Data
    var contentMode: ContentMode = .fill

    @State private var image: UIImage?

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                }
            }
            .clipped()
            .task(id: data) {
                let data = data
                image = await Task.detached(priority: .userInitiated) {
                    IssuePhoto.upright(data)
                }.value
            }
            .accessibilityHidden(true)
    }
}

/// A light passing down the paper while it is read. It exists only for as long
/// as the reading does.
private struct ScanSweep: View {
    var body: some View {
        GeometryReader { geo in
            Rectangle()
                .fill(ScanPaper.sweep)
                .frame(height: 90)
                .phaseAnimator([false, true]) { band, down in
                    band.offset(y: down ? geo.size.height : -90)
                } animation: { down in
                    down ? .easeInOut(duration: 1.1) : .linear(duration: 0.01)
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
