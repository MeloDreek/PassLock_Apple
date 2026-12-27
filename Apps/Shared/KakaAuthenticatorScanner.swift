import CoreImage
import Foundation
import Vision
#if os(iOS)
import AVFoundation
import SwiftUI
#endif

enum KakaAuthenticatorQR {
    /// Decode locally from an orientation-corrected, bounded thumbnail. Never open scanned links.
    static func read(_ data: Data) -> String? {
        guard !data.isEmpty, data.count <= 16 * 1024 * 1024,
              let image = KakaPhotoReader.thumbnail(data, size: 2560) else { return nil }
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]
        do {
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
            guard let results = request.results, results.count == 1 else { return nil }
            return payload(results[0].payloadStringValue)
        } catch {
            // Vision can fail to initialize an inference context on some runtimes.
            // Only fall back on engine errors. Never override an ambiguous result.
            let context = CIContext(options: [.useSoftwareRenderer: true])
            guard let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: context,
                                            options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]) else { return nil }
            let features = detector.features(in: CIImage(cgImage: image))
            guard features.count == 1, let qr = features.first as? CIQRCodeFeature else { return nil }
            return payload(qr.messageString)
        }
    }

    fileprivate static func payload(_ raw: String?) -> String? {
        guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              value.range(of: "otpauth://totp/", options: [.anchored, .caseInsensitive]) != nil
        else { return nil }
        return value
    }
}

#if os(iOS)
/// Read the dismissal action inside the full-screen presentation, not the account sheet.
struct KakaScannerCover: View {
    @Environment(\.dismiss) private var dismiss
    @State private var closing = false
    let onResult: (String?) -> Void

    var body: some View {
        Color.black
            .background(Color.black.ignoresSafeArea())
            .overlay {
                KakaAuthenticatorScanner { result in
                    finish { onResult(result) }
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .overlay {
                Image(systemName: "viewfinder").font(.system(size: 220, weight: .ultraLight))
                    .foregroundStyle(.white.opacity(0.8)).shadow(radius: 6)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            .overlay(alignment: .topTrailing) {
                Button { finish() } label: {
                    Image(systemName: "xmark").font(.headline).foregroundColor(.white)
                        .frame(width: 48, height: 48)
                        .background(.ultraThinMaterial, in: Circle())
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(KakaL("关闭", "Close"))
                .accessibilityIdentifier("totp.scan.close")
                .padding(16)
            }
            .overlay { KakaPrivacyCover() }
            .preferredColorScheme(.dark)
    }

    // A detection queued just before Close must not overwrite the user's draft.
    private func finish(_ apply: () -> Void = {}) {
        guard !closing else { return }
        closing = true
        dismiss()
        apply()
    }
}

struct KakaAuthenticatorScanner: UIViewControllerRepresentable {
    @Environment(\.scenePhase) private var phase
    /// nil means the camera is unavailable. An empty string means an unsupported or ambiguous QR.
    let onResult: (String?) -> Void

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.onResult = onResult
        controller.active = phase == .active
    }

    static func dismantleUIViewController(_ controller: Controller, coordinator: ()) {
        controller.onResult = nil
        controller.active = false
    }

    final class Controller: UIViewController {
        var onResult: ((String?) -> Void)?
        var active = false { didSet { updateCamera() } }
        private var visible = false
        private var requestingAccess = false
        private var completed = false
        private var stopping = false
        private var camera: Camera?
        private let preview = AVCaptureVideoPreviewLayer()

        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
            view.backgroundColor = .black
            preview.videoGravity = .resizeAspectFill
            view.layer.addSublayer(preview)
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            visible = true
            updateCamera()
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            visible = false
            updateCamera()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            preview.frame = view.bounds
            guard !stopping, let scene = view.window?.windowScene, let connection = preview.connection else { return }
            let orientation: UIInterfaceOrientation
            if #available(iOS 26, *) { orientation = scene.effectiveGeometry.interfaceOrientation }
            else { orientation = scene.interfaceOrientation }
            if #available(iOS 17, *) {
                let angle: CGFloat
                switch orientation {
                case .landscapeLeft: angle = 180
                case .landscapeRight: angle = 0
                case .portraitUpsideDown: angle = 270
                default: angle = 90
                }
                if connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
            } else if connection.isVideoOrientationSupported {
                connection.videoOrientation = AVCaptureVideoOrientation(rawValue: orientation.rawValue) ?? .portrait
            }
        }

        private func updateCamera() {
            guard !stopping else { return }
            guard active, visible, !completed else {
                guard let camera else { return }
                self.camera = nil
                preview.isHidden = true
                stopping = true
                // Detaching a preview while the capture queue starts or stops the
                // session can block the dismissal animation on the main thread.
                camera.stop { [weak self] in
                    guard let self else { return }
                    self.preview.session = nil
                    self.stopping = false
                    self.updateCamera()
                }
                return
            }
            guard camera == nil, !requestingAccess else { return }
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized:
                let camera = Camera { [weak self] sender, value in
                    // Ignore queued detections from an earlier session after a lock or dismissal.
                    guard let self, self.camera === sender else { return }
                    self.finish(value)
                }
                self.camera = camera
                preview.session = camera.session
                camera.start { [weak self] in
                    guard let self, self.camera === camera else { return }
                    // A preview connection only exists once the capture input has been attached.
                    self.preview.isHidden = false
                    self.viewIfLoaded?.setNeedsLayout()
                }
            case .notDetermined:
                guard AVCaptureDevice.default(for: .video) != nil else { return finish(nil) }
                requestingAccess = true
                AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                    DispatchQueue.main.async {
                        guard let self else { return }
                        self.requestingAccess = false
                        guard self.active, self.visible else { return }
                        if granted { self.updateCamera() }
                        else { self.finish(nil) }
                    }
                }
            default:
                finish(nil)
            }
        }

        private func finish(_ value: String?) {
            completed = true
            updateCamera()
            // A denial can occur in updateUIViewController. Defer the SwiftUI state change.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard self.active, self.visible else { self.completed = false; return }
                self.onResult?(value)
            }
        }
    }
}

/// Configuration, blocking start/stop calls and metadata delivery share one serial queue.
private final class Camera: NSObject, AVCaptureMetadataOutputObjectsDelegate, @unchecked Sendable {
    private static let queue = DispatchQueue(label: "PassLock.authenticator.camera")
    let session = AVCaptureSession()
    private let result: @MainActor (Camera, String?) -> Void

    init(result: @escaping @MainActor (Camera, String?) -> Void) {
        self.result = result
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(failed),
                                               name: AVCaptureSession.runtimeErrorNotification, object: session)
    }

    func start(onStarted: @escaping @MainActor @Sendable () -> Void) {
        Self.queue.async { [self] in
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
                    ?? AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input)
            else { return failed() }
            session.addInput(input)
            let output = AVCaptureMetadataOutput()
            guard session.canAddOutput(output) else { return failed() }
            session.addOutput(output)
            guard output.availableMetadataObjectTypes.contains(.qr) else { return failed() }
            output.setMetadataObjectsDelegate(self, queue: Self.queue)
            output.metadataObjectTypes = [.qr]
            session.startRunning()
            DispatchQueue.main.async(execute: onStarted)
        }
    }

    func stop(onStopped: @escaping @MainActor @Sendable () -> Void) {
        Self.queue.async { [self] in
            session.stopRunning()
            DispatchQueue.main.async(execute: onStopped)
        }
    }

    @objc private func failed() {
        DispatchQueue.main.async { [self] in result(self, nil) }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard !objects.isEmpty else { return }
        let object = objects.count == 1 ? objects.first as? AVMetadataMachineReadableCodeObject : nil
        let value = KakaAuthenticatorQR.payload(object?.stringValue) ?? ""
        DispatchQueue.main.async { [self] in result(self, value) }
    }
}
#endif
