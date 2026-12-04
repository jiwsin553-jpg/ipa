import AVFoundation
import SwiftUI
import UIKit

struct BarcodeCamera: UIViewControllerRepresentable {
    var result: (String) -> Void
    var failure: (String) -> Void

    func makeUIViewController(context: Context) -> BarcodeCameraController {
        BarcodeCameraController(result: result, failure: failure)
    }

    func updateUIViewController(_ controller: BarcodeCameraController, context: Context) {}

    static func dismantleUIViewController(_ controller: BarcodeCameraController, coordinator: ()) {
        controller.stop()
    }
}

final class BarcodeCameraController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    private let session = AVCaptureSession()
    private let work = DispatchQueue(label: "com.kal.ia.barcode")
    private let result: (String) -> Void
    private let failure: (String) -> Void
    private var preview: AVCaptureVideoPreviewLayer?
    private var completed = false

    init(result: @escaping (String) -> Void, failure: @escaping (String) -> Void) {
        self.result = result
        self.failure = failure
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) indisponível") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        Task {
            let allowed = await AVCaptureDevice.requestAccess(for: .video)
            guard !completed else { return }
            guard allowed else {
                failure("Câmera sem acesso. Digite o código ou habilite a câmera nos Ajustes do iPhone.")
                return
            }
            configure()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    private func configure() {
        guard let camera = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(input) else {
            failure("Câmera indisponível neste dispositivo.")
            return
        }
        let output = AVCaptureMetadataOutput()
        session.beginConfiguration()
        session.addInput(input)
        guard session.canAddOutput(output) else {
            session.commitConfiguration()
            failure("Leitura de códigos indisponível.")
            return
        }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        let requested: [AVMetadataObject.ObjectType] = [.ean8, .ean13, .upce, .itf14]
        let supported = requested.filter(output.availableMetadataObjectTypes.contains)
        output.metadataObjectTypes = supported
        session.commitConfiguration()
        guard !supported.isEmpty else { failure("Leitura de códigos indisponível."); return }
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        preview = layer
        work.async { [session] in session.startRunning() }
    }

    func stop() {
        completed = true
        work.async { [session] in if session.isRunning { session.stopRunning() } }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard !completed, let object = objects.first as? AVMetadataMachineReadableCodeObject,
              let value = object.stringValue else { return }
        let code = object.type == .upce ? Self.expandUPCE(value) : value
        guard let code, let valid = Barcode.normalized(code) else { return }
        stop()
        result(valid)
    }

    nonisolated static func expandUPCE(_ code: String) -> String? {
        let d = Array(code)
        guard d.count == 8, d[0] == "0" || d[0] == "1" else { return nil }
        let left = String(d[1...2]), middle = String(d[3...5])
        let expanded: String
        switch d[6] {
        case "0", "1", "2": expanded = left + String(d[6]) + "0000" + middle
        case "3": expanded = left + String(d[3]) + "00000" + String(d[4...5])
        case "4": expanded = left + String(d[3...4]) + "00000" + String(d[5])
        default: expanded = left + middle + "0000" + String(d[6])
        }
        return String(d[0]) + expanded + String(d[7])
    }
}
