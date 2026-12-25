// Documents on bills and expenses: photos, scans and PDFs (2.2.0).
import Foundation

extension L10n {
    private static func f(_ key: StaticString, _ value: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, defaultValue: value, locale: locale, bundle: .main)
    }

    /// Documents
    public static var mfTitle: LocalizedStringResource {
        f("mf_title", "Documents")
    }

    /// The invoice, the contract, whatever belongs with it.
    public static var mfBillHint: LocalizedStringResource {
        f("mf_bill_hint", "The invoice, the contract, whatever belongs with it.")
    }

    /// Photo
    public static var mfAddPhoto: LocalizedStringResource {
        f("mf_add_photo", "Photo")
    }

    /// Scan
    public static var mfScan: LocalizedStringResource {
        f("mf_scan", "Scan")
    }

    /// File
    public static var mfAddFile: LocalizedStringResource {
        f("mf_add_file", "File")
    }

    /// That file is too big. 20 MB at most.
    public static var mfTooLarge: LocalizedStringResource {
        f("mf_too_large", "That file is too big. 20 MB at most.")
    }

    /// Couldn't open that one. Photos and PDFs only.
    public static var mfUnreadable: LocalizedStringResource {
        f("mf_unreadable", "Couldn't open that one. Photos and PDFs only.")
    }

    /// That's the limit: %lld documents.
    public static func mfFull(_ a0: Int) -> LocalizedStringResource {
        f("mf_full", "That's the limit: \(a0) documents.")
    }

    /// Document %1$lld of %2$lld
    public static func mfDocumentOf(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        f("mf_document_of", "Document \(a0) of \(a1)")
    }

    /// Report document
    public static var mfReport: LocalizedStringResource {
        f("mf_report", "Report document")
    }

    /// Share
    public static var mfShare: LocalizedStringResource {
        f("mf_share", "Share")
    }

    /// Couldn't load it. Check your connection.
    public static var mfLoadFailed: LocalizedStringResource {
        f("mf_load_failed", "Couldn't load it. Check your connection.")
    }

    /// the documents
    public static var mfPart: LocalizedStringResource {
        f("mf_part", "the documents")
    }

    /// Has documents
    public static var mfHasDocuments: LocalizedStringResource {
        f("mf_has_documents", "Has documents")
    }

    /// Saved, but the documents didn't go up. Open the bill to add them again.
    public static var mfSavedPartly: LocalizedStringResource {
        f("mf_saved_partly", "Saved, but the documents didn't go up. Open the bill to add them again.")
    }

    /// Document
    public static var moderationKindDocument: LocalizedStringResource {
        f("moderation_kind_document", "Document")
    }

    /// Open the file
    public static var moderationOpenFile: LocalizedStringResource {
        f("moderation_open_file", "Open the file")
    }

}
