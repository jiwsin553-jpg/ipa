import SwiftUI
import UIKit
import ImageIO

// MARK: - GIF loading

/// Decodes the bundled pet GIFs once and keeps the animated image in memory.
/// Frame decoding is the expensive part, so a tiny NSCache avoids doing it on
/// every SwiftUI update. The cache is bounded: at most a handful of pets are
/// ever visible at the same time.
final class PetAnimationStore {
    static let shared = PetAnimationStore()

    private let animatedCache = NSCache<NSString, UIImage>()
    private let staticCache = NSCache<NSString, UIImage>()

    private init() {
        animatedCache.countLimit = 12
        staticCache.countLimit = 24
    }

    func animatedImage(for pet: PetID, dark: Bool) -> UIImage? {
        let name = pet.assetName(dark: dark)
        let key = name as NSString
        if let cached = animatedCache.object(forKey: key) { return cached }
        guard let data = Self.data(for: name) else { return nil }
        let image = Self.decodeGIF(data, animated: true) ?? UIImage(data: data)
        if let image { animatedCache.setObject(image, forKey: key) }
        return image
    }

    func staticImage(for pet: PetID, dark: Bool) -> UIImage? {
        let name = pet.assetName(dark: dark)
        let key = name as NSString
        if let cached = staticCache.object(forKey: key) { return cached }
        guard let data = Self.data(for: name) else { return nil }
        let image = Self.decodeGIF(data, animated: false) ?? UIImage(data: data)
        if let image { staticCache.setObject(image, forKey: key) }
        return image
    }

    private static func data(for name: String) -> Data? {
        let bundle = Bundle.main
        if let url = bundle.url(forResource: name, withExtension: "gif", subdirectory: "Pets") {
            return try? Data(contentsOf: url)
        }
        // Folder references can be flattened by some build configurations.
        guard let url = bundle.url(forResource: name, withExtension: "gif") else { return nil }
        return try? Data(contentsOf: url)
    }

    /// The masters are 512×512 but the biggest avatar is 132 pt. Decoding at
    /// 256 px keeps the artwork sharp on a 3× screen while using ~1.5 MB per
    /// animated pet instead of ~6 MB, which matters on older iPhones.
    private static let thumbnailPixels = 256

    private static func decodeGIF(_ data: Data, animated: Bool) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 1 else { return UIImage(data: data) }

        if !animated {
            return frame(at: 0, source: source).map { UIImage(cgImage: $0) }
        }

        var frames: [UIImage] = []
        var duration: Double = 0
        for index in 0..<count {
            guard let cgImage = frame(at: index, source: source) else { continue }
            frames.append(UIImage(cgImage: cgImage))
            duration += max(0.02, Self.delay(at: index, source: source))
        }
        guard !frames.isEmpty else { return nil }
        return UIImage.animatedImage(with: frames, duration: duration)
    }

    private static func frame(at index: Int, source: CGImageSource) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailPixels
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary)
            ?? CGImageSourceCreateImageAtIndex(source, index, nil)
    }

    private static func delay(at index: Int, source: CGImageSource) -> Double {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
              let gif = properties[kCGImagePropertyGIFDictionary] as? [CFString: Any] else {
            return 0.12
        }
        if let unclamped = gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double {
            return unclamped
        }
        return (gif[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.12
    }
}

/// UIKit host for the animated GIF. `isAnimating == false` keeps the first
/// frame on screen (Reduce Motion, off-screen grids, background).
struct PetGIFView: UIViewRepresentable {
    var pet: PetID
    var dark: Bool
    var isAnimating: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.backgroundColor = .clear
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        let key = "\(pet.rawValue)-\(dark ? "dark" : "light")"
        if context.coordinator.key != key {
            context.coordinator.key = key
            view.image = PetAnimationStore.shared.animatedImage(for: pet, dark: dark)
            context.coordinator.isAnimating = false
        }
        if isAnimating, !context.coordinator.isAnimating {
            view.startAnimating()
            context.coordinator.isAnimating = true
        } else if !isAnimating, context.coordinator.isAnimating {
            view.stopAnimating()
            context.coordinator.isAnimating = false
        }
    }

    static func dismantleUIView(_ uiView: UIImageView, coordinator: Coordinator) {
        uiView.stopAnimating()
        uiView.image = nil
    }

    final class Coordinator {
        var key: String?
        var isAnimating = false
    }
}

// MARK: - Avatar

@MainActor
struct PetAvatarView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isVisible = false

    var pet: PetID
    var size: CGFloat
    var animated: Bool = true
    var showsRing: Bool = true
    var ringColor: Color = Brand.blue.opacity(0.35)

    private var shouldAnimate: Bool {
        animated && isVisible && !reduceMotion && scenePhase == .active
    }

    var body: some View {
        PetGIFView(
            pet: pet,
            dark: scheme == .dark,
            isAnimating: shouldAnimate
        )
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay {
            if showsRing {
                Circle().strokeBorder(
                    LinearGradient(
                        colors: [ringColor, Brand.cyan.opacity(0.35)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: max(1.5, size * 0.018)
                )
            }
        }
        .shadow(color: Color.black.opacity(scheme == .dark ? 0.35 : 0.12), radius: size * 0.06, y: size * 0.025)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pet.accessibilityName)
        .onAppear { isVisible = true }
        .onDisappear { isVisible = false }
    }
}

@MainActor
struct PetThumbnailView: View {
    @Environment(\.colorScheme) private var scheme
    var pet: PetID
    var size: CGFloat

    var body: some View {
        Group {
            if let image = PetAnimationStore.shared.staticImage(for: pet, dark: scheme == .dark) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "pawprint.fill")
                    .font(.system(size: size * 0.4))
                    .foregroundStyle(Brand.blue)
                    .frame(width: size, height: size)
                    .background(Brand.blue.opacity(0.12))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

// MARK: - Picker

@MainActor
struct PetPickerSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var draft: PetID

    init(selected: PetID) {
        _draft = State(initialValue: selected)
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

    var body: some View {
        let t = Theme(scheme: scheme)
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    preview(t)
                    grid(t)
                    Text("Cada pet é uma animação própria, desenhada para o tema claro e o escuro. A escolha fica salva neste iPhone.")
                        .font(.system(.caption, design: .rounded))
                        .foregroundStyle(t.secondaryText)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                    Button {
                        Haptics.success(model.settings.hapticsEnabled)
                        model.updateAppearance { $0.selectedPet = draft }
                        dismiss()
                    } label: {
                        Text("Usar \(draft.name)")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.top, 4)
                }
                .padding(20)
            }
            .screenBackground(t)
            .navigationTitle("Escolher pet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar") { dismiss() }
                }
            }
        }
    }

    private func preview(_ t: Theme) -> some View {
        VStack(spacing: 10) {
            PetAvatarView(pet: draft, size: 132)
            Text(draft.name)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundStyle(t.primaryText)
            Text("Seu companheiro de hidratação")
                .font(.system(.caption, design: .rounded))
                .foregroundStyle(t.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(t.card)
                .overlay(
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .strokeBorder(t.cardStroke, lineWidth: 1)
                )
        )
    }

    private func grid(_ t: Theme) -> some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(PetID.allCases) { pet in
                Button {
                    Haptics.selection(model.settings.hapticsEnabled)
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                        draft = pet
                    }
                } label: {
                    VStack(spacing: 6) {
                        PetThumbnailView(pet: pet, size: 62)
                            .overlay {
                                Circle()
                                    .strokeBorder(
                                        draft == pet ? Brand.cyan : Color.clear,
                                        lineWidth: 3
                                    )
                            }
                            .padding(3)
                        Text(pet.name)
                            .font(.system(.caption2, design: .rounded).weight(.semibold))
                            .foregroundStyle(draft == pet ? t.primaryText : t.secondaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(draft == pet ? Brand.blue.opacity(0.12) : t.cardElevated)
                    )
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(pet.accessibilityName)
                .accessibilityAddTraits(draft == pet ? .isSelected : [])
            }
        }
    }
}
