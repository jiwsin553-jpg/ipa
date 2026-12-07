import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

struct PhotoInput: View {
    @Binding var photo: Data?
    @State private var gallery: PhotosPickerItem?
    @State private var camera = false
    @State private var error: String?

    var body: some View {
        Group {
            if let photo, let image = UIImage(data: photo) {
                Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 14)).accessibilityLabel("Foto selecionada")
            }
            PhotosPicker(selection: $gallery, matching: .images) { Label("Escolher da galeria", systemImage: "photo") }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button {
                    Task {
                        if await AVCaptureDevice.requestAccess(for: .video) { camera = true; error = nil }
                        else { error = "Câmera sem acesso. Escolha uma imagem da galeria ou use os Ajustes do iPhone." }
                    }
                } label: { Label("Tirar foto", systemImage: "camera") }
            }
            if photo != nil {
                Button("Remover foto", role: .destructive) { gallery = nil; photo = nil }
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.secondary) }
        }
        .task(id: gallery) {
            guard let gallery else { return }
            do {
                guard let bytes = try await gallery.loadTransferable(type: Data.self),
                      let original = UIImage(data: bytes), let encoded = Self.jpeg(original) else {
                    error = "Não foi possível abrir a imagem."
                    return
                }
                guard !Task.isCancelled else { return }
                self.gallery = nil
                photo = encoded
                error = nil
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
        .fullScreenCover(isPresented: $camera) {
            StillCamera { result in
                camera = false
                if let result { photo = Self.jpeg(result) }
            }.ignoresSafeArea()
        }
    }

    private static func jpeg(_ image: UIImage) -> Data? {
        let width = image.size.width, height = image.size.height
        guard width > 0, height > 0 else { return nil }
        let factor = min(1, 2200 / max(width, height))
        let size = CGSize(width: width * factor, height: height * factor)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return rendered.jpegData(compressionQuality: 0.83)
    }
}

private struct StillCamera: UIViewControllerRepresentable {
    var completion: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(completion) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let completion: (UIImage?) -> Void
        init(_ completion: @escaping (UIImage?) -> Void) { self.completion = completion }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { completion(nil) }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            completion(info[.originalImage] as? UIImage)
        }
    }
}
