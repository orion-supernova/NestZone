import SwiftUI
import UIKit
import Vision
import VisionKit

/// The document camera, as a full-screen cover. Hands back what it saw as
/// images; reading them is `ReceiptReader`'s job, off the main thread.
struct ReceiptCamera: UIViewControllerRepresentable {
    let onScan: ([UIImage]) -> Void
    let onCancel: () -> Void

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
            let pages = (0..<scan.pageCount).map { scan.imageOfPage(at: $0) }
            parent.onScan(pages)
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
