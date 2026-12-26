// LiveContainer Home • 2026-12-17
import SwiftUI
import PhotosUI
import ImageIO
import UniformTypeIdentifiers

enum LCHomeTheme: String, CaseIterable {
    case tide, dusk, forest, midnight, photo

    var name: String { "lc.home.\(rawValue)".loc }

    var colors: [Color] {
        switch self {
        case .tide, .photo:
            return [Color(red: 0.06, green: 0.14, blue: 0.43),
                    Color(red: 0.09, green: 0.41, blue: 0.89),
                    Color(red: 0.12, green: 0.85, blue: 0.86)]
        case .dusk:
            return [Color(red: 0.23, green: 0.10, blue: 0.38),
                    Color(red: 0.83, green: 0.25, blue: 0.45),
                    Color(red: 1, green: 0.64, blue: 0.35)]
        case .forest:
            return [Color(red: 0.02, green: 0.18, blue: 0.20),
                    Color(red: 0.02, green: 0.49, blue: 0.40),
                    Color(red: 0.62, green: 0.89, blue: 0.52)]
        case .midnight:
            return [Color(white: 0.03), Color(white: 0.12), Color(white: 0.28)]
        }
    }
}

struct LCHomeWallpaper: View {
    let theme: LCHomeTheme
    let image: UIImage?
    let dim: Double

    // A single set of drawing coordinates keeps the visible background and
    // both glass samples aligned. No wallpaper-sized SwiftUI subviews extend
    // beyond the Dock into the accessibility frames of other controls.
    func paint(in context: inout GraphicsContext, size: CGSize) {
        let bounds = CGRect(origin: .zero, size: size)
        guard !bounds.isEmpty else { return }
        if theme == .photo, let image, image.size.width > 0, image.size.height > 0 {
            let ratio = max(size.width / image.size.width, size.height / image.size.height)
            let width = image.size.width * ratio
            let height = image.size.height * ratio
            context.draw(Image(uiImage: image), in: CGRect(x: bounds.midX - width / 2,
                y: bounds.midY - height / 2, width: width, height: height))
        } else {
            let scale = max(size.width, size.height)
            let colors = theme.colors
            context.fill(Path(bounds), with: .linearGradient(Gradient(colors: colors), startPoint: .zero,
                endPoint: CGPoint(x: size.width, y: size.height)))
            let top = CGRect(x: size.width * 1.07 - scale * 0.64, y: size.height * 0.14 - scale * 0.64,
                             width: scale * 1.28, height: scale * 1.28)
            context.fill(Path(ellipseIn: top), with: .linearGradient(
                Gradient(colors: [colors[2], colors[1].opacity(0.1)]),
                startPoint: CGPoint(x: top.minX, y: top.maxY), endPoint: CGPoint(x: top.maxX, y: top.minY)))
            let bottom = CGRect(x: size.width * 0.29 - scale * 0.71, y: size.height * 1.38 - scale * 0.71,
                                width: scale * 1.42, height: scale * 1.42)
            context.fill(Path(ellipseIn: bottom), with: .linearGradient(
                Gradient(colors: [colors[1].opacity(0.8), colors[0]]),
                startPoint: CGPoint(x: bottom.midX, y: bottom.minY), endPoint: CGPoint(x: bottom.midX, y: bottom.midY)))
        }
        if dim > 0 { context.fill(Path(bounds), with: .color(.black.opacity(dim))) }
    }

    var body: some View {
        Canvas(opaque: true) { context, size in paint(in: &context, size: size) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private enum LCHomePhoto {
    static let previewLimit = 384

    static func location() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                    appropriateFor: nil, create: true)
            .appendingPathComponent("LCHomeWallpaper.jpg")
    }

    private static func thumbnail(_ url: URL, limit: Int) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: limit,
            kCGImageSourceShouldCacheImmediately: true
        ]
        let input = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, input),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }

    // Read a small first frame from the same protected, size-limited JPEG.
    // This also works for existing installations, with no second file that
    // could outlive a replacement or be out of sync after an interrupted save.
    static func preview() -> UIImage? {
        guard let url = try? location() else { return nil }
        return thumbnail(url, limit: previewLimit)
    }

    // Decode at display size directly from the picker file. The temporary
    // file only exists within the item provider's completion handler.
    static func save(_ sourceURL: URL) throws -> UIImage {
        guard let data = thumbnail(sourceURL, limit: 2304)?.jpegData(compressionQuality: 0.9),
              let image = UIImage(data: data) else { throw CocoaError(.fileReadCorruptFile) }
        try data.write(to: location(), options: [.atomic, .completeFileProtection])
        return image
    }

    static func load() -> UIImage? {
        guard let url = try? location(), let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    static func remove() throws {
        let url = try location()
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}

// Sample the center of the lower part of a custom wallpaper just once, off
// the main thread. The dim slider can then change contrast without decoding it.
struct LCHomeWallpaperSample {
    let image: UIImage
    let brightness: Double
    private(set) var folderColor = UIColor(white: 0.55, alpha: 1)

    init(_ image: UIImage) {
        // Full-size samples are always prepared off the main thread. The
        // small first frame from ImageIO has already been decoded.
        self.image = image.preparingForDisplay() ?? image
        guard let source = self.image.cgImage else { brightness = 0; return }
        // Cache a flat, wallpaper-derived colour once per photo. No
        // live backdrop pass or transparent texture while swiping pages.
        if let sample = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) {
            sample.interpolationQuality = .high
            sample.draw(source, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            if let bytes = sample.data?.assumingMemoryBound(to: UInt8.self) {
                folderColor = UIColor(red: CGFloat(bytes[0]) / 255, green: CGFloat(bytes[1]) / 255,
                                      blue: CGFloat(bytes[2]) / 255, alpha: 1)
            }
        }
        let width = CGFloat(source.width)
        let height = CGFloat(source.height)
        let region = CGRect(x: width * 0.41, y: height * 0.69, width: width * 0.18, height: height * 0.18)
        // Explicit sRGB and RGBA bytes keep the contrast decision independent
        // of a display's grayscale conversion and internal row alignment.
        let side = 8
        var rgba = [UInt8](repeating: 0, count: side * side * 4)
        guard let band = source.cropping(to: region.integral),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { brightness = 0; return }
        let drawn = rgba.withUnsafeMutableBytes { buffer -> Bool in
            let format = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side,
                                          bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: space, bitmapInfo: format) else { return false }
            context.interpolationQuality = .high
            context.draw(band, in: CGRect(x: 0, y: 0, width: side, height: side))
            context.flush()
            return true
        }
        guard drawn else { brightness = 0; return }
        var total = 0
        for i in stride(from: 0, to: rgba.count, by: 4) {
            total += 2126 * Int(rgba[i]) + 7152 * Int(rgba[i + 1]) + 722 * Int(rgba[i + 2])
        }
        brightness = Double(total) / Double(side * side * 255 * 10000)
    }
}

private struct LCHomePhotoFrames {
    let full: LCHomeWallpaperSample
    let preview: LCHomeWallpaperSample?

    // Prepare the fallback during the decode, never in the memory warning.
    init(_ image: UIImage, reusing preview: LCHomeWallpaperSample? = nil) {
        let sample = LCHomeWallpaperSample(image)
        full = sample
        let limit = CGFloat(LCHomePhoto.previewLimit)
        if let preview {
            self.preview = preview
        } else if max(image.size.width, image.size.height) <= limit {
            self.preview = sample
        } else {
            let size = CGSize(width: limit, height: limit)
            self.preview = sample.image.preparingThumbnail(of: size).map(LCHomeWallpaperSample.init)
        }
    }
}

final class LCHomePhotoStore: ObservableObject {
    @Published private var full: LCHomeWallpaperSample?
    private var preview: LCHomeWallpaperSample?
    private var sample: LCHomeWallpaperSample? { full ?? preview }
    var image: UIImage? { sample?.image }
    var brightness: Double { sample?.brightness ?? 0 }
    var folderColor: UIColor { sample?.folderColor ?? UIColor(white: 0.55, alpha: 1) }
    @Published private(set) var busy = false
    @Published var error: String?
    private var generation = 0
    private var loading = false

    init() {
        // A SwiftUI task can run well after the first frame or a scene
        // snapshot. Supply the wallpaper and the glass with the same image now.
        if UserDefaults.standard.string(forKey: "LCHomeTheme") == LCHomeTheme.photo.rawValue {
            preview = LCHomePhoto.preview().map(LCHomeWallpaperSample.init)
        }
    }

    @MainActor func reduceMemory() {
        generation += 1
        loading = false
        // Keep the visible photo even when protected data is inaccessible.
        if preview != nil, full != nil { full = nil }
    }

    @MainActor func loadIfNeeded() async {
        guard full == nil, !busy, !loading else { return }
        let current = generation
        let firstFrame = preview
        loading = true
        let photo = await Task.detached(priority: .userInitiated) {
            LCHomePhoto.load().map { LCHomePhotoFrames($0, reusing: firstFrame) }
        }.value
        guard generation == current else { return }
        loading = false
        // A transient read failure must not replace the photo with a preset.
        guard let photo else { return }
        preview = photo.preview
        full = photo.full
    }

    func choose(_ provider: NSItemProvider, onSuccess: @escaping () -> Void) {
        generation += 1
        loading = false
        busy = true
        provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, error in
            let result = Result<LCHomePhotoFrames, Error> {
                if let error { throw error }
                guard let url else { throw CocoaError(.fileReadCorruptFile) }
                return LCHomePhotoFrames(try LCHomePhoto.save(url))
            }
            DispatchQueue.main.async {
                self.busy = false
                switch result {
                case .success(let frames):
                    self.preview = frames.preview
                    self.full = frames.full
                    onSuccess()
                case .failure(let error):
                    self.error = error.localizedDescription
                }
            }
        }
    }

    func remove() -> Bool {
        do {
            try LCHomePhoto.remove()
            generation += 1
            loading = false
            preview = nil
            full = nil
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
}

struct LCHomePhotoPicker: UIViewControllerRepresentable {
    let picked: (NSItemProvider?) -> Void

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let picked: (NSItemProvider?) -> Void
        init(picked: @escaping (NSItemProvider?) -> Void) { self.picked = picked }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picked(results.first?.itemProvider)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(picked: picked) }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}
}

struct LCHomeStyleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var photo: LCHomePhotoStore
    @Binding var theme: LCHomeTheme
    @Binding var dim: Double
    @Binding var names: Bool
    @Binding var large: Bool
    @Binding var showDock: Bool
    @Binding var style: LCHomeLauncherStyle
    @State private var choosing = false

    var body: some View {
        NavigationView {
            Form {
                Section { LCHomeHostLink() }
                Section {
                    Picker(LCHomeLookText.label("launcher", "Home Screen style"), selection: $style) {
                        ForEach(LCHomeLauncherStyle.allCases, id: \.self) { item in
                            Text(verbatim: item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("home.launcherStyle")
                    preview
                } header: {
                    Text(LCHomeLookText.label("launcher", "Home Screen style"))
                } footer: {
                    Text(LCHomeLookText.label("barHint", "Tap to search or slide to change pages."))
                }
                Section {
                    HStack(spacing: 10) {
                        ForEach(LCHomeTheme.allCases, id: \.self) { item in
                            if item != .photo || photo.image != nil {
                                Button {
                                    theme = item
                                } label: {
                                    // The decorative canvas ignores touches. Give the
                                    // button its own hit area, even without a checkmark.
                                    Rectangle().fill(Color.clear)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 56)
                                        .background {
                                            LCHomeWallpaper(theme: item, image: photo.image, dim: 0)
                                        }
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .overlay {
                                            if item == theme {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .foregroundColor(.white).shadow(radius: 2)
                                            }
                                        }
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(photo.busy)
                                .accessibilityIdentifier("home.wallpaper.\(item.rawValue)")
                                .accessibilityLabel(item.name)
                                .accessibilityAddTraits(item == theme ? .isSelected : [])
                            }
                        }
                    }
                    if photo.busy {
                        ProgressView()
                    } else {
                        Button { choosing = true } label: {
                            Label("lc.home.choose".loc, systemImage: "photo.on.rectangle")
                        }
                        if photo.image != nil {
                            Button("lc.home.remove".loc, role: .destructive) {
                                if photo.remove(), theme == .photo { theme = .tide }
                            }
                        }
                    }
                    VStack(alignment: .leading) {
                        Text("lc.home.shade".loc)
                        Slider(value: $dim, in: 0...0.7) { Text("lc.home.shade".loc) }
                    }
                }
                Section {
                    Toggle("lc.home.large".loc, isOn: $large)
                    Toggle("lc.home.names".loc, isOn: $names)
                    Toggle("lc.home.showDock".loc, isOn: $showDock)
                        .accessibilityIdentifier("home.showDock")
                } footer: {
                    Text(showDock ? "lc.home.hint".loc : "lc.home.hiddenDockHint".loc)
                }
            }
            .navigationTitle("lc.home.style".loc)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("lc.common.done".loc) { dismiss() }.disabled(photo.busy)
                        .accessibilityIdentifier("home.styleDone")
                }
            }
            .sheet(isPresented: $choosing) {
                LCHomePhotoPicker { provider in
                    choosing = false
                    if let provider { photo.choose(provider) { theme = .photo } }
                }
            }
            .alert("lc.common.error".loc, isPresented: Binding(
                get: { photo.error != nil }, set: { if !$0 { photo.error = nil } }
            )) {
                Button("lc.common.ok".loc) { photo.error = nil }
            } message: { Text(photo.error ?? "") }
        }
        .navigationViewStyle(.stack)
        .interactiveDismissDisabled(photo.busy)
    }

    private var preview: some View {
        let darkInk = theme == .photo && photo.brightness * (1 - dim) > 0.63
        let wallpaper = LCHomeWallpaper(theme: theme, image: photo.image, dim: dim)
        return wallpaper
            .frame(height: showDock ? 142 : 84)
            .overlay {
                GeometryReader { proxy in
                    previewControls(darkInk: darkInk)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .environment(\.homeGlassCanvas, LCHomeGlassCanvas(wallpaper, in: proxy, fullBleed: false))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("lc.home.preview".loc)
            .accessibilityValue(style.title)
    }

    private func previewControls(darkInk: Bool) -> some View {
        VStack(spacing: 12) {
            LCHomeSearchLabel()
                .foregroundColor(darkInk ? .black : .white)
                .padding(.horizontal, 12)
                .frame(minWidth: 78, minHeight: 30)
                .background { LCHomeSurface(style: style, role: .indicator, shape: Capsule(), darkInk: darkInk) }
            if showDock {
                HStack(spacing: 0) {
                    ForEach(LCHomeShortcut.allCases, id: \.self) { shortcut in
                        LCHomeShortcutIcon(symbol: shortcut.symbol, colors: shortcut.colors,
                                           size: style == .glass ? 45 : 42, style: style)
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(maxWidth: 300, minHeight: 72)
                .background {
                    LCHomeSurface(style: style, role: .dock, shape: RoundedRectangle(
                        cornerRadius: 29, style: .continuous), darkInk: darkInk)
                }
                .padding(.horizontal, 10)
            }
        }
    }
}
