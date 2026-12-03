// Generated from a string spec; hand-edit freely afterwards.
import Foundation

extension L10n {
    private static func m(_ key: StaticString, _ value: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, defaultValue: value, locale: locale, bundle: .main)
    }

    /// Photo %1$lld of %2$lld
    public static func issueCommentPhotoOf(_ a0: Int, _ a1: Int) -> LocalizedStringResource {
        m("issue_comment_photo_of", "Photo \(a0) of \(a1)")
    }

    /// Remove photo %lld
    public static func issueCommentPhotoRemove(_ a0: Int) -> LocalizedStringResource {
        m("issue_comment_photo_remove", "Remove photo \(a0)")
    }

    /// %lld photos on this note
    public static func issueCommentPhotoCount(_ a0: Int) -> LocalizedStringResource {
        m("issue_comment_photo_count", "\(a0) photos on this note")
    }

    /// Last time: %@
    public static func issueLastTime(_ a0: String) -> LocalizedStringResource {
        m("issue_last_time", "Last time: \(a0)")
    }

    /// Attach to this note
    public static var issueCommentPhotoAttach: LocalizedStringResource {
        m("issue_comment_photo_attach", "Attach to this note")
    }

    /// Add to the problem
    public static var issueCommentPhotoToProblem: LocalizedStringResource {
        m("issue_comment_photo_to_problem", "Add to the problem")
    }

}
