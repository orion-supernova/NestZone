@preconcurrency import AVFoundation
import SwiftUI

/// The scanner's camera: one back-camera photo at a time.
///
/// Every touch of the capture session happens on its own queue, which is what
/// makes it safe to hand around.
final class ScanCamera: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    enum Availability: Sendable {
        case asking, ready, denied, missing
    }

    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "com.walhallaa.NestZone.scan")
    private var isConfigured = false
    private var waiting: CheckedContinuation<Data?, Never>?

    /// Asks for the camera if it has to, and starts it.
    func start() async -> Availability {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            return .missing
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else { return .denied }
        default: return .denied
        }
        return await withCheckedContinuation { done in
            queue.async {
                if !self.isConfigured {
                    guard let input = try? AVCaptureDeviceInput(device: device) else {
                        done.resume(returning: .missing)
                        return
                    }
                    self.session.beginConfiguration()
                    self.session.sessionPreset = .photo
                    if self.session.canAddInput(input) { self.session.addInput(input) }
                    if self.session.canAddOutput(self.output) { self.session.addOutput(self.output) }
                    self.session.commitConfiguration()
                    self.isConfigured = true
                }
                if !self.session.isRunning { self.session.startRunning() }
                done.resume(returning: .ready)
            }
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    /// `nil` when the camera could not take it, or one is already being taken.
    func take() async -> Data? {
        await withCheckedContinuation { done in
            queue.async {
                guard self.session.isRunning, self.waiting == nil, self.output.connection(with: .video) != nil else {
                    done.resume(returning: nil)
                    return
                }
                self.waiting = done
                self.output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
            }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        queue.async {
            self.waiting?.resume(returning: data)
            self.waiting = nil
        }
    }
}

struct ScanPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class Surface: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    }

    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        if let layer = view.layer as? AVCaptureVideoPreviewLayer {
            layer.session = session
            layer.videoGravity = .resizeAspectFill
        }
        return view
    }

    func updateUIView(_ view: Surface, context: Context) {}
}
