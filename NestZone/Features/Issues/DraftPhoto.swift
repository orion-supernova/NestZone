import Foundation
import UIKit

/// A picture picked for a note, compressed and not yet sent.
///
/// Holds the two files that will go up and the small one the bar draws, which
/// is decoded once at pick time so no `body` ever decodes an image.
public struct DraftPhoto: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let upload: IssuePhotoUpload
    public let preview: UIImage
}
