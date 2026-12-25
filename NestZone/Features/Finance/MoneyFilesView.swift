import ComposableArchitecture
import PDFKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Where a document can come from. A screen offers the ones it has no control
/// for already: the expense page has its own photo tile, so it asks for files.
enum MoneyFileSource: Hashable {
    case photos, scan, files
}

/// The documents on a bill or an expense, as one sideways strip: what is
/// there, what is on its way up, and a tile per way of adding more.
///
/// `leading` and `trailing` are the host's own tiles in the same strip (an
/// expense's receipt photos and its photo tile), so a thing's pictures and
/// its papers read as one row.
struct MoneyFilesStrip<Leading: View, Trailing: View>: View {
    @Bindable var store: StoreOf<MoneyFilesFeature>
    let sources: [MoneyFileSource]
    let tile: CGSize
    /// Set when this house cannot add here: every add tile asks this instead,
    /// so nobody picks and uploads a file only to be refused after it.
    var onLocked: (() -> Void)?
    let leading: () -> Leading
    let trailing: () -> Trailing

    init(
        store: StoreOf<MoneyFilesFeature>,
        sources: [MoneyFileSource] = [.photos, .scan, .files],
        tile: CGSize = CGSize(width: 84, height: 112),
        onLocked: (() -> Void)? = nil,
        @ViewBuilder leading: @escaping () -> Leading,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.store = store
        self.sources = sources
        self.tile = tile
        self.onLocked = onLocked
        self.leading = leading
        self.trailing = trailing
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picked: [PhotosPickerItem] = []
    @State private var scanning = false
    @State private var importing = false

    var body: some View {
        let files = store.shown.filter { !ModerationDirectory.shared.isPhotoHidden($0.storageID) }
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    leading()
                    ForEach(Array(files.enumerated()), id: \.element.id) { position, file in
                        Button { store.send(.binding(.set(\.viewing, file.id))) } label: {
                            MoneyFileTile(
                                thumbnail: .remote(file.thumbURL.flatMap(URL.init(string:))),
                                isPDF: file.kind == .pdf,
                                name: file.name,
                                size: tile
                            )
                        }
                        .buttonStyle(.pressable)
                        .accessibilityLabel(Text(file.name ?? String(localized: L10n.mfDocumentOf(position + 1, files.count))))
                    }
                    ForEach(store.pending) { upload in
                        ZStack(alignment: .topTrailing) {
                            MoneyFileTile(
                                thumbnail: .local(upload.thumbnail?.data),
                                isPDF: upload.isPDF,
                                name: upload.name,
                                size: tile
                            )
                            Button { store.send(.pendingRemoved(upload.id)) } label: {
                                Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, .black.opacity(0.55))
                                    .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                            }
                            .accessibilityLabel(Text(L10n.commonRemove))
                        }
                    }
                    ForEach(0..<store.uploading, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.secondary.opacity(0.15))
                            .frame(width: tile.width, height: tile.height)
                            .overlay { ProgressView().controlSize(.small) }
                            .accessibilityHidden(true)
                    }
                    if store.isEncoding {
                        ProgressView().frame(width: tile.width, height: tile.height)
                    }
                    trailing()
                    if store.room > 0 { addTiles }
                }
            }
            .scrollIndicators(.hidden)
            .animation(reduceMotion ? nil : Motion.spring, value: files.map(\.id))

            if let notice = store.notice {
                Text(notice)
                    .font(.caption)
                    .foregroundStyle(Palette.dangerText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task { await store.send(.task).finish() }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task {
                store.send(.encodingBegan)
                var datas: [Data] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self) { datas.append(data) }
                }
                let missed = items.count - datas.count
                let uploads = await Task.detached(priority: .userInitiated) {
                    datas.compactMap { MoneyFileEncoding.photo($0) }
                }.value
                store.send(.encoded(uploads, tooLarge: 0, unreadable: missed + datas.count - uploads.count))
            }
        }
        .fullScreenCover(isPresented: $scanning) {
            ReceiptCamera(onScan: { images in
                scanning = false
                Task {
                    store.send(.encodingBegan)
                    let uploads = await Task.detached(priority: .userInitiated) {
                        images.compactMap { MoneyFileEncoding.photo($0) }
                    }.value
                    store.send(.encoded(uploads, tooLarge: 0, unreadable: images.count - uploads.count))
                }
            }, onCancel: { scanning = false }, maxPages: max(1, store.room))
            .ignoresSafeArea()
        }
        .fileImporter(
            isPresented: $importing,
            allowedContentTypes: [.pdf, .image],
            allowsMultipleSelection: true
        ) { result in
            guard case let .success(urls) = result, !urls.isEmpty else { return }
            Task {
                store.send(.encodingBegan)
                let results = await Task.detached(priority: .userInitiated) {
                    urls.map { MoneyFileEncoding.file(at: $0) }
                }.value
                var uploads: [MoneyFileUpload] = []
                var tooLarge = 0
                var unreadable = 0
                for result in results {
                    switch result {
                    case let .success(upload): uploads.append(upload)
                    case .failure(.tooLarge): tooLarge += 1
                    case .failure(.unreadable): unreadable += 1
                    }
                }
                store.send(.encoded(uploads, tooLarge: tooLarge, unreadable: unreadable))
            }
        }
        .fullScreenCover(isPresented: $store.viewing.isPresent(), onDismiss: { store.send(.viewerDismissed) }) {
            MoneyFileViewer(
                files: files,
                index: files.firstIndex { $0.id == store.viewing } ?? 0,
                me: ModerationDirectory.shared.userID,
                onReport: { store.send(.reportTapped($0)) },
                onRemove: { store.send(.removeTapped($0)) }
            )
        }
        .hostedSheet(item: $store.scope(state: \.report, action: \.report)) { store in
            ReportSheet(store: store)
        }
    }

    @ViewBuilder
    private var addTiles: some View {
        if sources.contains(.photos), let onLocked {
            Button(action: onLocked) {
                MoneyFileAddTile(symbol: "photo.badge.plus", title: L10n.mfAddPhoto, height: tile.height)
            }
            .buttonStyle(.pressable)
        } else if sources.contains(.photos) {
            PhotosPicker(selection: $picked, maxSelectionCount: max(1, store.room), matching: .images) {
                MoneyFileAddTile(symbol: "photo.badge.plus", title: L10n.mfAddPhoto, height: tile.height)
            }
            .buttonStyle(.pressable)
        }
        if sources.contains(.scan), ReceiptCamera.isAvailable {
            Button { if let onLocked { onLocked() } else { scanning = true } } label: {
                MoneyFileAddTile(symbol: "doc.viewfinder", title: L10n.mfScan, height: tile.height)
            }
            .buttonStyle(.pressable)
        }
        if sources.contains(.files) {
            Button { if let onLocked { onLocked() } else { importing = true } } label: {
                MoneyFileAddTile(symbol: "doc.badge.plus", title: L10n.mfAddFile, height: tile.height)
            }
            .buttonStyle(.pressable)
        }
    }
}

extension MoneyFilesStrip where Leading == EmptyView, Trailing == EmptyView {
    init(
        store: StoreOf<MoneyFilesFeature>,
        sources: [MoneyFileSource] = [.photos, .scan, .files],
        tile: CGSize = CGSize(width: 84, height: 112),
        onLocked: (() -> Void)? = nil
    ) {
        self.init(store: store, sources: sources, tile: tile, onLocked: onLocked, leading: { EmptyView() }, trailing: { EmptyView() })
    }
}

/// The card a bill keeps its papers in.
struct MoneyFilesCard: View {
    let store: StoreOf<MoneyFilesFeature>
    var hint: LocalizedStringResource?
    var onLocked: (() -> Void)?

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(L10n.mfTitle, subtitle: hint, symbol: "paperclip")
                MoneyFilesStrip(store: store, tile: CGSize(width: 72, height: 96), onLocked: onLocked)
            }
        }
    }
}

// MARK: - Tiles

/// One document in the strip: its small picture, or a page glyph and its name
/// when there is none to draw. A PDF says so in the corner.
private struct MoneyFileTile: View {
    enum Thumbnail {
        case remote(URL?)
        case local(Data?)
    }

    let thumbnail: Thumbnail
    let isPDF: Bool
    let name: String?
    let size: CGSize

    var body: some View {
        ZStack {
            switch thumbnail {
            case let .remote(url?):
                RemoteImage(url: url, targetSize: size, persistence: .disk)
            case let .local(data?):
                if let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    glyph
                }
            case .remote(nil), .local(nil):
                glyph
            }
        }
        .frame(width: size.width, height: size.height)
        .background(.quaternary)
        .clipShape(.rect(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .bottomLeading) {
            if isPDF {
                Text(verbatim: "PDF")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.6), in: .rect(cornerRadius: 4, style: .continuous))
                    .padding(5)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(.rect(cornerRadius: 12, style: .continuous))
    }

    private var glyph: some View {
        VStack(spacing: 6) {
            Image(systemName: isPDF ? "doc.richtext" : "photo")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.secondaryText)
            if let name, !name.isEmpty {
                Text(name)
                    .font(.caption2)
                    .foregroundStyle(.secondaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 4)
            }
        }
    }
}

private struct MoneyFileAddTile: View {
    let symbol: String
    let title: LocalizedStringResource
    let height: CGFloat

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.title3.weight(.semibold))
            Text(title).font(.caption.weight(.medium)).lineLimit(1)
        }
        .foregroundStyle(.accentText)
        .frame(width: 84, height: height)
        .background(.quaternary, in: .rect(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Viewer

/// A document at full size, paged, on black: a photo that zooms, or a PDF
/// that scrolls. Share sends the file itself, which is the point of keeping
/// an invoice. Report and remove sit where a receipt's do.
struct MoneyFileViewer: View {
    let files: [MoneyFile]
    @State var index: Int
    let me: UserID?
    let onReport: (MoneyFileID) -> Void
    let onRemove: (MoneyFileID) -> Void

    @Environment(\.dismiss) private var dismiss
    /// The current document on disk, once it is: what Share hands over.
    @State private var local: [MoneyFileID: URL] = [:]

    init(
        files: [MoneyFile],
        index: Int,
        me: UserID?,
        onReport: @escaping (MoneyFileID) -> Void,
        onRemove: @escaping (MoneyFileID) -> Void
    ) {
        self.files = files
        _index = State(initialValue: index)
        self.me = me
        self.onReport = onReport
        self.onRemove = onRemove
    }

    private var current: MoneyFile? { files.indices.contains(index) ? files[index] : nil }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(Array(files.enumerated()), id: \.element.id) { position, file in
                    Group {
                        switch file.kind {
                        case .image:
                            ZoomablePhoto(url: file.url.flatMap(URL.init(string:)))
                        case .pdf:
                            MoneyPDFPage(file: file) { local[file.id] = $0 }
                                // Under the controls, not behind them.
                                .padding(.top, 64)
                        }
                    }
                    .tag(position)
                    .accessibilityLabel(Text(file.name ?? String(localized: L10n.mfDocumentOf(position + 1, files.count))))
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea(edges: .bottom)
        }
        .overlay(alignment: .topLeading) {
            control("xmark", label: L10n.commonClose) { dismiss() }.padding(12)
        }
        .overlay(alignment: .topTrailing) {
            if let file = current {
                HStack(spacing: 10) {
                    if let url = local[file.id] {
                        ShareLink(item: url) { glyph("square.and.arrow.up") }
                            .accessibilityLabel(Text(L10n.mfShare))
                    }
                    if file.uploadedBy != me {
                        control("flag.fill", label: L10n.mfReport) { onReport(file.id) }
                    }
                    if file.canRemove {
                        control("trash", label: L10n.commonRemove) { onRemove(file.id) }
                    }
                }
                .padding(12)
            }
        }
        .overlay(alignment: .bottom) {
            if let file = current {
                VStack(spacing: 2) {
                    if let name = file.name, !name.isEmpty {
                        Text(name).font(.footnote.weight(.medium)).lineLimit(1)
                    }
                    if files.count > 1 {
                        Text(L10n.mfDocumentOf(index + 1, files.count)).font(.caption)
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.black.opacity(0.45), in: .capsule)
                .padding(.bottom, 16)
                .opacity(file.name?.isEmpty == false || files.count > 1 ? 1 : 0)
                .allowsHitTesting(false)
            }
        }
        .task(id: current?.id) {
            guard let file = current, local[file.id] == nil else { return }
            if let url = try? await MoneyFileCache.shared.localURL(for: file) { local[file.id] = url }
        }
        .onChange(of: files.count) { _, count in if count == 0 { dismiss() } }
        .preferredColorScheme(.dark)
    }

    private func glyph(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .frame(width: 40, height: 40)
            .background(.black.opacity(0.45), in: .circle)
            .contentShape(.circle)
    }

    private func control(_ symbol: String, label: LocalizedStringResource, action: @escaping () -> Void) -> some View {
        Button(action: action) { glyph(symbol) }
            .buttonStyle(.pressable)
            .accessibilityLabel(Text(label))
    }
}

/// One PDF: fetched once, then drawn by PDFKit, which scrolls its pages,
/// zooms, and asks for a password when the file has one.
private struct MoneyPDFPage: View {
    let file: MoneyFile
    /// The file on disk, for the viewer's Share: after a retry too.
    let onReady: (URL) -> Void

    private enum Phase: Equatable { case loading, ready(URL), failed }
    @State private var phase: Phase = .loading
    @State private var attempt = 0

    var body: some View {
        Group {
            switch phase {
            case .loading:
                ProgressView().tint(.white)
            case let .ready(url):
                PDFKitView(url: url)
            case .failed:
                VStack(spacing: 12) {
                    Text(L10n.mfLoadFailed)
                        .font(.subheadline)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    Button { attempt += 1 } label: { Text(L10n.commonRetry) }
                        .buttonStyle(.bordered)
                        .tint(.white)
                }
                .padding(24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: attempt) {
            phase = .loading
            do {
                let url = try await MoneyFileCache.shared.localURL(for: file)
                phase = .ready(url)
                onReady(url)
            } catch is CancellationError {
                // Paged away mid-load; the next visit starts again.
            } catch {
                phase = .failed
            }
        }
    }
}

private struct PDFKitView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.backgroundColor = .black
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.autoScales = true
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document?.documentURL != url { view.document = PDFDocument(url: url) }
    }
}

/// Documents fetched for viewing and sharing, kept in the temporary directory
/// under their own names (so a shared invoice arrives as "Invoice March.pdf",
/// not as a storage id). A storage id never changes what it holds, so a file
/// already here is the file; the system clears the directory by itself.
actor MoneyFileCache {
    static let shared = MoneyFileCache()

    private var inFlight: [String: Task<URL, any Error>] = [:]

    func localURL(for file: MoneyFile) async throws -> URL {
        if let running = inFlight[file.storageID] { return try await running.value }
        let task = Task { try await Self.fetch(file) }
        inFlight[file.storageID] = task
        defer { inFlight[file.storageID] = nil }
        return try await task.value
    }

    private static func fetch(_ file: MoneyFile) async throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "MoneyFiles", directoryHint: .isDirectory)
            .appending(path: file.storageID, directoryHint: .isDirectory)
        let destination = folder.appending(path: fileName(for: file), directoryHint: .notDirectory)
        if FileManager.default.fileExists(atPath: destination.path) { return destination }

        guard let remote = file.url.flatMap(URL.init(string:)) else { throw AppError.offline }
        let (downloaded, response) = try await URLSession.shared.download(from: remote)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw AppError.offline
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: downloaded, to: destination)
        return destination
    }

    /// The document's own name with the right ending, safe as one path
    /// component. A photo with no name is "Document.jpg".
    private static func fileName(for file: MoneyFile) -> String {
        // A photo is stored as a JPEG whatever it was picked as, so its name
        // takes that ending and "IMG_0412.HEIC" does not lie about itself.
        let ending = file.kind == .pdf ? "pdf" : "jpg"
        let cleaned = (file.name ?? "")
            .components(separatedBy: CharacterSet(charactersIn: "/\\:\u{0}"))
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let stem = (cleaned as NSString).deletingPathExtension
        let base = stem.isEmpty || stem.hasPrefix(".") ? "Document" : stem
        return "\(base).\(ending)"
    }
}
