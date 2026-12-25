import Foundation
import PDFKit
import UIKit
import UniformTypeIdentifiers

/// A document ready to go up: the file itself, a small picture of it, and what
/// the server keeps beside it. A photo is squeezed like a receipt; a PDF goes
/// up as it is, because a lease re-encoded is a lease nobody can search.
public struct MoneyFileUpload: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let file: PhotoUpload
    /// The photo at 320 px, or a PDF's first page. `nil` for a PDF that would
    /// not draw (a locked one): it is still attached.
    public let thumbnail: PhotoUpload?
    public let name: String?
    public let pages: Int?

    public init(file: PhotoUpload, thumbnail: PhotoUpload?, name: String? = nil, pages: Int? = nil) {
        self.id = UUID()
        self.file = file
        self.thumbnail = thumbnail
        self.name = name
        self.pages = pages
    }

    public var isPDF: Bool { file.contentType == MoneyFileEncoding.pdfType }
}

/// Turns what a person picked, scanned or imported into a `MoneyFileUpload`.
/// Pure work on bytes: call it off the main thread.
public enum MoneyFileEncoding {
    public static let pdfType = "application/pdf"

    public enum Failure: Error, Equatable, Sendable {
        /// Past the server's limit; nothing would be gained by trying.
        case tooLarge
        /// Not a picture and not a PDF, or one that would not open.
        case unreadable
    }

    /// A picked or scanned picture, squeezed on the receipt's own ladder.
    public static func photo(_ data: Data, name: String? = nil) -> MoneyFileUpload? {
        guard let both = ReceiptPhotoEncoding.encode(data) else { return nil }
        return MoneyFileUpload(file: both.full, thumbnail: both.thumbnail, name: name)
    }

    public static func photo(_ image: UIImage) -> MoneyFileUpload? {
        guard let both = ReceiptPhotoEncoding.encode(image) else { return nil }
        return MoneyFileUpload(file: both.full, thumbnail: both.thumbnail)
    }

    /// A PDF as it is, with its first page drawn small.
    public static func pdf(_ data: Data, name: String?) -> Result<MoneyFileUpload, Failure> {
        guard data.count <= MoneyFileLimits.pdfBytes else { return .failure(.tooLarge) }
        guard let document = PDFDocument(data: data), document.pageCount > 0 else {
            return .failure(.unreadable)
        }
        var thumbnail: PhotoUpload?
        if !document.isLocked, let page = document.page(at: 0) {
            let box = page.bounds(for: .mediaBox).size
            let longest = max(box.width, box.height, 1)
            let size = CGSize(width: box.width / longest * 640, height: box.height / longest * 640)
            let picture = page.thumbnail(of: size, for: .mediaBox)
            thumbnail = PhotoCompressor.compress(picture, plan: IssuePhoto.thumbnailPlan)?.upload
        }
        return .success(MoneyFileUpload(
            file: PhotoUpload(data: data, contentType: pdfType),
            thumbnail: thumbnail,
            name: name,
            pages: document.pageCount
        ))
    }

    /// A file from the Files app: a PDF or a picture. Reads it inside its
    /// security scope, so the URL may be one the importer handed over.
    public static func file(at url: URL) -> Result<MoneyFileUpload, Failure> {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let name = url.lastPathComponent.isEmpty ? nil : url.lastPathComponent
        let type = UTType(filenameExtension: url.pathExtension)
        let isImage = type?.conforms(to: .image) ?? false
        // A PDF past the limit is refused before it is read into memory.
        if !isImage, let bytes = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
           bytes > MoneyFileLimits.pdfBytes {
            return .failure(.tooLarge)
        }
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else {
            return .failure(.unreadable)
        }
        if isImage {
            return photo(data, name: name).map(Result.success) ?? .failure(.unreadable)
        }
        // By what the bytes say, not the extension: "invoice" with no suffix
        // is still a PDF.
        if type?.conforms(to: .pdf) == true || data.prefix(5) == Data("%PDF-".utf8) {
            return pdf(data, name: name)
        }
        return photo(data, name: name).map(Result.success) ?? .failure(.unreadable)
    }
}
