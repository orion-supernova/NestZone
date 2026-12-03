import SwiftUI
import UIKit
import Vision
import VisionKit

/// The document camera, as a full-screen cover. Hands back what it saw as
/// images; reading them is `ReceiptReader`'s job, off the main thread.
struct ReceiptCamera: UIViewControllerRepresentable {
    let onScan: ([UIImage]) -> Void
    let onCancel: () -> Void
    /// A caller that reads small type (a cookbook page) caps how many pages it
    /// takes and how big each is, as it is produced; receipts take them all.
    var maxPages = Int.max
    var maxEdge: CGFloat?

    static var isAvailable: Bool { VNDocumentCameraViewController.isSupported }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let parent: ReceiptCamera
        init(_ parent: ReceiptCamera) { self.parent = parent }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            let count = min(scan.pageCount, parent.maxPages)
            let pages = (0..<count).map { index -> UIImage in
                let page = scan.imageOfPage(at: index)
                guard let edge = parent.maxEdge else { return page }
                return Self.downscaled(page, maxEdge: edge)
            }
            parent.onScan(pages)
        }
        private static func downscaled(_ image: UIImage, maxEdge: CGFloat) -> UIImage {
            let longest = max(image.size.width, image.size.height) * image.scale
            guard longest > maxEdge, longest > 0 else { return image }
            let ratio = maxEdge / longest
            let size = CGSize(width: image.size.width * image.scale * ratio, height: image.size.height * image.scale * ratio)
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = 1
            return UIGraphicsImageRenderer(size: size, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { parent.onCancel() }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: any Error) { parent.onCancel() }
    }
}

/// On-device text recognition for receipts. Rows are rebuilt from the
/// recognised boxes by their height on the page, so "Milk" on the left and
/// "1,29" on the right come back as one line for `ReceiptParser`.
enum ReceiptReader {
    static func read(_ images: [UIImage]) async -> [String] {
        await Task.detached(priority: .userInitiated) {
            var rows: [String] = []
            for image in images {
                guard let cgImage = image.cgImage else { continue }
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = false
                request.recognitionLanguages = ["en-US", "tr-TR", "sv-SE"]
                let handler = VNImageRequestHandler(cgImage: cgImage)
                do { try handler.perform([request]) } catch { continue }
                let boxes = (request.results ?? []).compactMap { observation -> (String, CGRect)? in
                    guard let text = observation.topCandidates(1).first?.string else { return nil }
                    return (text, observation.boundingBox)
                }
                rows.append(contentsOf: lines(from: boxes))
            }
            return rows
        }.value
    }

    /// Vision's origin is bottom-left; boxes whose vertical centres are within
    /// half a text height share a row, read left to right.
    static func lines(from boxes: [(String, CGRect)]) -> [String] {
        let sorted = boxes.sorted { $0.1.midY > $1.1.midY }
        var groups: [[(String, CGRect)]] = []
        for box in sorted {
            if var last = groups.last, let reference = last.first,
               abs(reference.1.midY - box.1.midY) < max(reference.1.height, box.1.height) * 0.6 {
                last.append(box)
                groups[groups.count - 1] = last
            } else {
                groups.append([box])
            }
        }
        return groups.map { $0.sorted { $0.1.minX < $1.1.minX }.map(\.0).joined(separator: " ") }
    }
}
