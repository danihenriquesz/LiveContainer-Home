// LiveContainer Home • 2026-12-22
// This is a presentation adapter. Runtime lookups continue to use the real
// displayName, appInfo, launch URLs, container selection and bundle identifiers.
import SwiftUI
import UIKit
import ImageIO
import UniformTypeIdentifiers

enum LCHomeLookText {
    private final class Resources {}
    static func label(_ key: String, _ fallback: String) -> String {
        Bundle(for: Resources.self).localizedString(forKey: key, value: fallback, table: "HomeAppearance")
    }
    static let edit = label("edit", "Name and icon")
    static let save = label("save", "Save")
    static let cancel = label("cancel", "Cancel")
    static let name = label("name", "Display name")
    static let resetName = label("resetName", "Use original name")
    static let icon = label("icon", "Icon")
    static let photo = label("photo", "Choose a photo")
    static let file = label("file", "Choose a file")
    static let resetIcon = label("resetIcon", "Use original icon")
    static let note = label("note", "Only the appearance of this copy in LiveContainer changes. All its containers share the same name and icon.")
    static let error = label("error", "Couldn’t save changes")
    static let invalid = label("invalid", "Choose a different image.")
    static let conflict = label("conflict", "This app changed. Reopen the editor and try again.")
    static let host = label("host", "LiveContainer on the Home Screen")
}

// All UI consumers share the small manifest, including both presentations of
// the app list. PNGs are opened only when their tiles actually come into view.
final class LCHomeLooks: ObservableObject {
    static let shared = LCHomeLooks()
    private let files: LCHomeAppearanceStore
    private let thumbnails = NSCache<NSUUID, UIImage>()
    @Published private(set) var revision = 0

    private init() {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        files = LCHomeAppearanceStore(root: root)
        thumbnails.totalCostLimit = 12 * 1024 * 1024
    }

    subscript(key: String?) -> LCHomeAppearance { files[key] }

    func image(_ id: UUID?) -> UIImage? {
        guard let id else { return nil }
        if let hit = thumbnails.object(forKey: id as NSUUID) { return hit }
        guard let data = files.imageData(id), let image = UIImage(data: data), let cg = image.cgImage,
              cg.width <= 384, cg.height <= 384 else { return nil }
        thumbnails.setObject(image, forKey: id as NSUUID, cost: cg.bytesPerRow * cg.height)
        return image
    }

    func save(_ key: String, name: String?, icon: LCHomeAppearanceStore.IconEdit) throws {
        let old = files[key]
        try files.save(key: key, name: name, icon: icon)
        guard old != files[key] else { return }
        if let id = old.icon { thumbnails.removeObject(forKey: id as NSUUID) }
        revision &+= 1
    }

    func move(from old: String?, to new: String?) throws {
        guard let old, let new, old != new else { return }
        try files.move(from: old, to: new)
        revision &+= 1
    }
}

extension LCAppModel {
    var homeKey: String? {
        LCHomeAppearance.key(bundleID: bundleIdentifier, path: appInfo.relativeBundlePath, shared: uiIsShared)
    }
    var homeName: String { LCHomeLooks.shared[homeKey].name ?? displayName }

    func matchesHomeSearch(_ query: String) -> Bool {
        homeName.localizedStandardContains(query) || displayName.localizedStandardContains(query)
            || bundleIdentifier.localizedStandardContains(query)
    }

    func homeIcon(_ dark: Bool) -> UIImage {
        let looks = LCHomeLooks.shared
        return looks.image(looks[homeKey].icon) ?? appInfo.iconIsDarkIcon(dark) ?? UIImage(systemName: "app.fill") ?? UIImage()
    }
}

// Decode an oriented thumbnail from the selected file. Redraw only the central
// square, dropping metadata and references to the original photo or file.
enum LCHomeIconImport {
    static func png(from url: URL) throws -> Data {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1024,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let length = min(image.width, image.height)
        let rect = CGRect(x: (image.width - length) / 2, y: (image.height - length) / 2,
                          width: length, height: length)
        guard length > 0, let square = image.cropping(to: rect) else { throw CocoaError(.fileReadCorruptFile) }
        let side = CGFloat(min(length, 384))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).pngData { _ in
            UIImage(cgImage: square).draw(in: CGRect(x: 0, y: 0, width: side, height: side))
        }
    }
}

struct LCHomeEditTarget: Identifiable {
    let model: LCAppModel
    let id = UUID()
    let key: String
    let saved: LCHomeAppearance

    init?(_ model: LCAppModel) {
        guard let key = model.homeKey else { return nil }
        self.model = model
        self.key = key
        saved = LCHomeLooks.shared[key]
    }
}

struct LCHomeAppEditor: View {
    private let target: LCHomeEditTarget
    @Environment(\.dismiss) private var dismiss
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var dark = false
    @State private var draft: String
    @State private var iconEdit = LCHomeAppearanceStore.IconEdit.keep
    @State private var imported: UIImage?
    @State private var showPhotos = false
    @State private var showFiles = false
    @State private var busy = false
    @State private var error: String?
    @FocusState private var focus: Bool

    init(target: LCHomeEditTarget) {
        self.target = target
        _draft = State(initialValue: target.saved.name ?? "")
    }

    private var original: String { target.model.displayName }
    private var alias: String? { LCHomeAppearance.alias(draft, original: original) }
    private var hasIcon: Bool {
        switch iconEdit {
        case .keep: return target.saved.icon != nil
        case .original: return false
        case .png: return true
        }
    }
    private var preview: UIImage {
        switch iconEdit {
        case .keep: return target.model.homeIcon(dark)
        case .png: if let imported { return imported }
        case .original: break
        }
        return target.model.appInfo.iconIsDarkIcon(dark) ?? UIImage(systemName: "app.fill") ?? UIImage()
    }

    var body: some View {
        NavigationView {
            Form {
                Section {
                    VStack(spacing: 9) {
                        Image(uiImage: preview)
                            .resizable().scaledToFill().frame(width: 84, height: 84)
                            .background(Color(uiColor: .secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
                            .shadow(color: .black.opacity(0.13), radius: 5, y: 2)
                            .accessibilityHidden(true)
                        Text(verbatim: alias ?? original).font(.headline).lineLimit(2)
                            .multilineTextAlignment(.center).accessibilityIdentifier("look.preview")
                        if alias != nil {
                            Text(verbatim: original).font(.subheadline).foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                        Text(verbatim: target.model.appInfo.relativeBundlePath ?? target.model.bundleIdentifier)
                            .font(.caption).foregroundColor(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                }.listRowBackground(Color.clear)

                Section(LCHomeLookText.name) {
                    HStack {
                        TextField(original, text: $draft)
                            .accessibilityLabel(LCHomeLookText.name)
                            .accessibilityIdentifier("look.name")
                            .focused($focus).submitLabel(.done).disableAutocorrection(true)
                            .onChange(of: draft) { value in
                                if value.count > LCHomeAppearance.limit { draft = String(value.prefix(LCHomeAppearance.limit)) }
                            }
                        if !draft.isEmpty {
                            Button { draft = "" } label: {
                                Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                                    .frame(width: 36, height: 36)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(LCHomeLookText.resetName)
                            .accessibilityIdentifier("look.resetName")
                        }
                    }
                }
                Section {
                    Button { focus = false; showPhotos = true } label: {
                        Label(LCHomeLookText.photo, systemImage: "photo.on.rectangle")
                    }.accessibilityIdentifier("look.photo")
                    Button { focus = false; showFiles = true } label: {
                        Label(LCHomeLookText.file, systemImage: "folder")
                    }.accessibilityIdentifier("look.file")
                    if hasIcon {
                        Button { iconEdit = .original } label: {
                            Label(LCHomeLookText.resetIcon, systemImage: "arrow.counterclockwise")
                        }.accessibilityIdentifier("look.resetIcon")
                    }
                    if busy { ProgressView() }
                } header: {
                    Text(LCHomeLookText.icon)
                } footer: {
                    Text(LCHomeLookText.note)
                }
            }
            .disabled(busy)
            .navigationTitle(LCHomeLookText.edit)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(LCHomeLookText.cancel) { dismiss() }.accessibilityIdentifier("look.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(LCHomeLookText.save, action: save).disabled(busy).accessibilityIdentifier("look.save")
                }
            }
            .sheet(isPresented: $showPhotos) {
                LCHomePhotoPicker { provider in
                    showPhotos = false
                    guard let provider else { return }
                    busy = true
                    provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, _ in
                        // The provider owns this URL only for the lifetime of the callback.
                        let data = url.flatMap { try? LCHomeIconImport.png(from: $0) }
                        DispatchQueue.main.async { finish(data) }
                    }
                }
            }
            .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image]) { result in
                switch result {
                case .success(let url):
                    busy = true
                    DispatchQueue.global(qos: .userInitiated).async {
                        let access = url.startAccessingSecurityScopedResource()
                        defer { if access { url.stopAccessingSecurityScopedResource() } }
                        let data = try? LCHomeIconImport.png(from: url)
                        DispatchQueue.main.async { finish(data) }
                    }
                case .failure(let failure):
                    if (failure as? CocoaError)?.code != .userCancelled { error = failure.localizedDescription }
                }
            }
            .alert(LCHomeLookText.edit, isPresented: Binding(
                get: { error != nil }, set: { if !$0 { error = nil } }
            )) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "") }
        }
        .navigationViewStyle(.stack)
    }

    private func finish(_ bytes: Data?) {
        busy = false
        guard let bytes, let image = UIImage(data: bytes) else {
            error = LCHomeLookText.invalid
            return
        }
        imported = image
        iconEdit = .png(bytes)
    }

    private func save() {
        guard target.model.homeKey == target.key, LCHomeLooks.shared[target.key] == target.saved else {
            error = LCHomeLookText.conflict
            return
        }
        do {
            try LCHomeLooks.shared.save(target.key, name: alias, icon: iconEdit)
            dismiss()
        } catch {
            self.error = LCHomeLookText.error + "\n" + error.localizedDescription
        }
    }
}
