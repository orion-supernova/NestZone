import Foundation
import UIKit

/// How a receipt photo is squeezed: JPEG only (somebody forwards a receipt to
/// the person who owes them, and a storage URL has to open anywhere), enough
/// pixels that small print stays legible, about 400 KB, plus the 320-pixel copy
/// the ledger row draws.
public enum ReceiptPhotoEncoding {
    public static let plan = PhotoCompressionPlan(
        byteBudget: 400 * 1024,
        qualitySteps: [0.78, 0.68, 0.58, 0.48],
        edgeLadder: [2000, 1700, 1400],
        allowsHEIC: false
    )

    /// Both files for one picked or scanned photo, or `nil` if unreadable.
    public static func encode(_ data: Data) -> IssuePhotoUpload? {
        guard let image = IssuePhoto.upright(data) else { return nil }
        return encode(image)
    }

    public static func encode(_ image: UIImage) -> IssuePhotoUpload? {
        guard let full = PhotoCompressor.compress(image, plan: plan),
              let thumbnail = PhotoCompressor.compress(image, plan: IssuePhoto.thumbnailPlan)
        else { return nil }
        return IssuePhotoUpload(full: full.upload, thumbnail: thumbnail.upload)
    }
}
