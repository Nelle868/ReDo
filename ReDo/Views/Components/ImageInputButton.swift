import SwiftData
import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

enum ImageSource: String, Identifiable {
    /// Document camera (auto edge detection). Hidden where unsupported (Simulator).
    case camera
    /// Photos library. Several can be picked and are stacked.
    case library
    /// Photos library filtered to the Screenshots album.
    case screenshots
    /// Files app: PDF, JPG, JPEG, PNG.
    case files
    /// Clipboard (a copied screenshot, image, or PDF).
    case paste
    var id: String { rawValue }
}

/// Presents the chosen source and hands back one normalized JPEG. Multiple
/// screenshots / PDF pages are stacked top to bottom into a single image.
struct ImageInputModifier: ViewModifier {
    @Binding var source: ImageSource?
    let onImage: (Data) -> Void

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showingCamera = false
    @State private var showingLibrary = false
    @State private var libraryFilter: PHPickerFilter = .images
    @State private var showingFiles = false
    @State private var errorMessage: String?

    func body(content: Content) -> some View {
        content
            .onChange(of: source) { _, newValue in
                switch newValue {
                case .camera: showingCamera = true
                case .library:
                    libraryFilter = .images
                    showingLibrary = true
                case .screenshots:
                    libraryFilter = .screenshots
                    showingLibrary = true
                case .files: showingFiles = true
                case .paste: paste()
                case nil: break
                }
                source = nil
            }
            .fullScreenCover(isPresented: $showingCamera) {
                DocumentScanner { image in
                    if let data = ImageProcessing.normalizedJPEG(image) { onImage(data) }
                }
                .ignoresSafeArea()
            }
            .photosPicker(isPresented: $showingLibrary, selection: $pickerItems,
                          maxSelectionCount: ImageProcessing.maxPages,
                          selectionBehavior: .ordered, matching: libraryFilter)
            .onChange(of: pickerItems) { _, items in
                guard !items.isEmpty else { return }
                pickerItems = []
                Task {
                    var files: [Data] = []
                    for item in items {
                        if let raw = try? await item.loadTransferable(type: Data.self) { files.append(raw) }
                    }
                    await process(files)
                }
            }
            .fileImporter(isPresented: $showingFiles, allowedContentTypes: ImageProcessing.importTypes,
                          allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls):
                    Task { await process(urls.prefix(ImageProcessing.maxPages).compactMap(Self.read)) }
                case .failure(let error):
                    errorMessage = error.localizedDescription
                }
            }
            .alert("Couldn't add that file", isPresented: Binding(get: { errorMessage != nil },
                                                                  set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
    }

    private static func read(_ url: URL) -> Data? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try? Data(contentsOf: url)
    }

    private func paste() {
        let board = UIPasteboard.general
        if let pdf = board.data(forPasteboardType: UTType.pdf.identifier) {
            Task { await process([pdf]) }
        } else if let images = board.images, !images.isEmpty {
            let files = images.compactMap { $0.pngData() }
            Task { await process(files) }
        } else {
            errorMessage = "There's no image or PDF on the clipboard. Copy a screenshot first."
        }
    }

    private func process(_ files: [Data]) async {
        guard !files.isEmpty else {
            errorMessage = ImageProcessing.ImportError.unreadable.localizedDescription
            return
        }
        let result = await Task.detached(priority: .userInitiated) {
            Result { try ImageProcessing.combinedJPEG(from: files) }
        }.value
        switch result {
        case .success(let data): onImage(data)
        case .failure(let error): errorMessage = error.localizedDescription
        }
    }
}

/// iPad / Mac drag and drop: drop screenshots, photos, or PDFs onto a view.
struct ImageDropModifier: ViewModifier {
    let onImage: (Data) -> Void
    @State private var targeted = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if targeted {
                    RoundedRectangle(cornerRadius: Radius.section, style: .continuous)
                        .strokeBorder(Palette.accent, style: StrokeStyle(lineWidth: 2, dash: [6]))
                        .allowsHitTesting(false)
                }
            }
            .onDrop(of: [.pdf, .image], isTargeted: $targeted) { providers in
                Task { await load(providers) }
                return true
            }
    }

    private func load(_ providers: [NSItemProvider]) async {
        var files: [Data] = []
        for provider in providers.prefix(ImageProcessing.maxPages) {
            let type: UTType = provider.hasItemConformingToTypeIdentifier(UTType.pdf.identifier) ? .pdf : .image
            if let data = await withCheckedContinuation({ (cont: CheckedContinuation<Data?, Never>) in
                _ = provider.loadDataRepresentation(for: type) { data, _ in cont.resume(returning: data) }
            }) { files.append(data) }
        }
        guard !files.isEmpty,
              let data = await Task.detached(priority: .userInitiated, operation: {
                  try? ImageProcessing.combinedJPEG(from: files)
              }).value else { return }
        onImage(data)
    }
}

extension View {
    func imageInput(_ source: Binding<ImageSource?>, onImage: @escaping (Data) -> Void) -> some View {
        modifier(ImageInputModifier(source: source, onImage: onImage))
    }

    func imageDrop(onImage: @escaping (Data) -> Void) -> some View {
        modifier(ImageDropModifier(onImage: onImage))
    }
}

/// Whether the clipboard holds an image or PDF (checked without triggering the paste prompt).
@Observable
final class ClipboardWatcher {
    static let shared = ClipboardWatcher()
    private(set) var hasImage = false

    private init() {
        refresh()
        for name in [UIPasteboard.changedNotification, UIApplication.didBecomeActiveNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
    }

    func refresh() {
        let board = UIPasteboard.general
        hasImage = board.hasImages || board.contains(pasteboardTypes: [UTType.pdf.identifier])
    }
}

/// The two image kinds the Add Problem / Redo screens offer next to "Text".
enum ImageKind {
    /// Camera + photo library.
    case photo
    /// Files app (PDF, JPG, JPEG, PNG), plus the Screenshots album and Paste.
    case upload

    var sources: [ImageSource] {
        switch self {
        case .photo: return DocumentScanner.isSupported ? [.camera, .library] : [.library]
        case .upload: return [.files, .screenshots, .paste]
        }
    }
}

extension ImageSource {
    var pillTitle: String {
        switch self {
        case .camera: return "Camera"
        case .library: return "Library"
        case .screenshots: return "Screenshots"
        case .files: return "Browse Files"
        case .paste: return "Paste"
        }
    }

    var menuTitle: String {
        switch self {
        case .camera: return "Take Photo"
        case .library: return "Choose Photo"
        case .screenshots: return "Choose Screenshot"
        case .files: return "Browse Files (PDF, JPG, PNG)"
        case .paste: return "Paste from Clipboard"
        }
    }

    var symbol: String {
        switch self {
        case .camera: return "camera"
        case .library: return "photo"
        case .screenshots: return "square.and.arrow.up"
        case .files: return "folder"
        case .paste: return "doc.on.clipboard"
        }
    }
}

/// Figma `.photo-options` pills for one image kind.
struct ImageSourceButtons: View {
    @Binding var source: ImageSource?
    var kind: ImageKind = .photo

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.s) { ForEach(kind.sources) { button($0) } }
            VStack(spacing: Spacing.s) { ForEach(kind.sources) { button($0) } }
        }
    }

    private func button(_ value: ImageSource) -> some View {
        Button { source = value } label: {
            Label(value.pillTitle, systemImage: value.symbol)
                .textStyle(.smallStrong)
                .foregroundStyle(Palette.accent)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, Spacing.m)
                .frame(minHeight: Metrics.chip)
                .background(Palette.accentSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(PressableStyle(scale: 0.95))
    }
}

/// Menu items for one image kind.
struct ImageSourceMenuItems: View {
    @Binding var source: ImageSource?
    var kind: ImageKind

    var body: some View {
        ForEach(kind.sources) { value in
            Button(value.menuTitle, systemImage: value.symbol) { source = value }
        }
    }
}

/// A menu offering the sources for one image kind (used to add or replace an image).
struct ImageSourceMenu<Label: View>: View {
    @Binding var source: ImageSource?
    var kind: ImageKind = .photo
    var onRemove: (() -> Void)? = nil
    @ViewBuilder let label: () -> Label

    var body: some View {
        Menu {
            ImageSourceMenuItems(source: $source, kind: kind)
            if let onRemove {
                Button("Remove", systemImage: "trash", role: .destructive, action: onRemove)
            }
        } label: { label() }
    }
}
