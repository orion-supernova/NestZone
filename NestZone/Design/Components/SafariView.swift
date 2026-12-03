import SafariServices
import SwiftUI

/// A web page in the system's Safari view, over the app: the manual for an
/// appliance, read without leaving. Only for http and https; anything else
/// would throw in `SFSafariViewController`, which is why callers pass a URL
/// that has already been checked (`AssetDocument.manualLink`).
struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

/// A page to present, as an item a sheet can take.
struct WebPage: Identifiable, Equatable {
    let url: URL
    var id: URL { url }
}
