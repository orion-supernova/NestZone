import os
import UIKit
import Vision

/// Pages waiting to be read. The reader takes each one out as it reaches it,
/// so a page's pixels are freed once its text is found instead of all of
/// them living until the scan ends.
final class CookbookPageBuffer: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<[UIImage?]>(initialState: [])

    init(_ images: [UIImage]) {
        lock.withLock { $0 = Array(images.prefix(CookbookPageParser.maxPages)) }
    }

    var count: Int { lock.withLock { $0.count } }

    func take(_ index: Int) -> UIImage? {
        lock.withLock { pages in
            guard pages.indices.contains(index) else { return nil }
            defer { pages[index] = nil }
            return pages[index]
        }
    }
}

/// On-device reading of cookbook pages: Vision finds the text and where it
/// stands, `CookbookPageParser` makes a draft of it. Nothing here touches the
/// network, and nothing is kept.
enum CookbookPageReader {
    /// What a scan gives the composer: the draft, and the first page squeezed
    /// to a cover photo's size, for the person who ticks "use the page".
    struct Result: Sendable {
        var recipe: ScannedRecipe
        var photo: PhotoUpload?
    }

    /// Stops the detached work when the screen that asked is gone: a
    /// detached task does not inherit cancellation, so it is told.
    private final class Stop: Sendable {
        private let flag = OSAllocatedUnfairLock(initialState: false)
        var isStopped: Bool { flag.withLock { $0 } }
        func stop() { flag.withLock { $0 = true } }
    }

    static func scan(_ buffer: CookbookPageBuffer) async -> Result {
        let stop = Stop()
        return await withTaskCancellationHandler {
            await Task.detached(priority: .userInitiated) {
                var pages: [[CookbookTextBox]] = []
                var photo: PhotoUpload?
                for index in 0..<buffer.count {
                    if stop.isStopped { break }
                    // One page at a time, released as soon as it is read.
                    autoreleasepool {
                        guard let image = buffer.take(index) else { return }
                        pages.append(boxes(on: image))
                        if index == 0, !stop.isStopped {
                            photo = PhotoCompressor.compress(image, plan: RecipePhoto.plan)?.upload
                        }
                    }
                }
                if stop.isStopped { return Result(recipe: ScannedRecipe(), photo: nil) }
                return Result(recipe: CookbookPageParser.parse(pages: pages), photo: photo)
            }.value
        } onCancel: {
            stop.stop()
        }
    }

    /// Accurate recognition with language correction (a recipe's words are
    /// ordinary words), in the three languages the app is written in.
    private static func boxes(on image: UIImage) -> [CookbookTextBox] {
        guard let cgImage = image.cgImage else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["en-US", "tr-TR", "sv-SE"]
        let handler = VNImageRequestHandler(cgImage: cgImage)
        do { try handler.perform([request]) } catch { return [] }
        return (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            let box = observation.boundingBox
            return CookbookTextBox(text: text, x: box.minX, y: box.minY, width: box.width, height: box.height)
        }
    }
}
