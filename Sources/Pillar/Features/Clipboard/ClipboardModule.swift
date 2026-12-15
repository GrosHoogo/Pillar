import AppKit
import PillarCore
import Vision

/// Opt-in clipboard history. Polls `NSPasteboard.changeCount` (the only public change signal) every 0.5 s
/// while enabled; nothing is read or stored while the module is off.
@MainActor
final class ClipboardModule: NSObject, PillarModule, MenuContributing {
    let descriptor = ModuleDescriptor(
        id: "clipboard", name: "Clipboard History", systemImage: "doc.on.clipboard",
        summary: "Remembers what you copy so you can search and re-copy it. Off by default; password managers are excluded.",
        defaultEnabled: false)

    let store = ClipboardStore()
    var policy = ClipboardPrivacyPolicy()

    private let file = JSONFileStore<[ClipboardItem]>(name: "clipboard.json")
    private var timer: Timer?
    private var lastChangeCount = NSPasteboard.general.changeCount
    private var restoring = true

    override init() {
        super.init()
        store.onChange = { [weak self] items in
            guard let self, !self.restoring else { return }
            try? self.file.save(items)
        }
    }

    func start(context: ModuleContext) {
        restoring = true
        if store.items.isEmpty, let saved = file.load() {
            for item in saved.reversed() { store.add(item) }
        }
        restoring = false
        lastChangeCount = NSPasteboard.general.changeCount
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        t.tolerance = 0.25
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: Capture

    private func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChangeCount else { return }
        lastChangeCount = pb.changeCount
        let types = pb.types?.map(\.rawValue) ?? []
        let front = NSWorkspace.shared.frontmostApplication
        guard policy.shouldRecord(frontmostBundleID: front?.bundleIdentifier, pasteboardTypes: types) else { return }
        let source = front?.localizedName

        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            store.add(ClipboardItem(kind: .file, text: urls.map(\.path).joined(separator: "\n"), sourceApp: source))
        } else if let text = pb.string(forType: .string), !text.isEmpty {
            store.add(ClipboardItem(kind: ClipboardClassifier.kind(forText: text), text: text, sourceApp: source))
        } else if let image = NSImage(pasteboard: pb), let png = Self.pngData(image, maxDimension: 1024) {
            let size = image.size
            let added = store.add(ClipboardItem(kind: .image, text: "Image \(Int(size.width))×\(Int(size.height))",
                                                imageData: png, sourceApp: source))
            recognizeText(in: png, for: added.id)
        }
    }

    /// On-device OCR (Apple Vision) so screenshots can be found by the text they contain.
    private func recognizeText(in png: Data, for id: UUID) {
        Task { [weak self] in
            // The Vision work runs off the main actor; only the plain string comes back.
            let text = await Task.detached(priority: .utility) { Self.recognizedText(in: png) }.value
            guard !text.isEmpty else { return }
            self?.store.setRecognizedText(id: id, text)
        }
    }

    nonisolated private static func recognizedText(in png: Data) -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        try? VNImageRequestHandler(data: png).perform([request])
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return lines.joined(separator: "\n")
    }

    private static func pngData(_ image: NSImage, maxDimension: CGFloat) -> Data? {
        let scale = min(1, maxDimension / max(image.size.width, image.size.height, 1))
        let target = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        let out = NSImage(size: target)
        out.lockFocus()
        image.draw(in: NSRect(origin: .zero, size: target))
        out.unlockFocus()
        guard let tiff = out.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    // MARK: Actions

    /// Puts an item back on the pasteboard without re-recording it.
    func copyAgain(_ item: ClipboardItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch item.kind {
        case .image:
            if let data = item.imageData, let image = NSImage(data: data) { pb.writeObjects([image]) }
        case .file:
            pb.writeObjects(item.text.split(separator: "\n").map { URL(fileURLWithPath: String($0)) as NSURL })
        default:
            pb.setString(item.text, forType: .string)
        }
        lastChangeCount = pb.changeCount
    }

    func clearHistory() {
        store.clear()
    }

    func menuItems() -> [NSMenuItem] {
        let clear = NSMenuItem(title: L10n.tr("Clear Clipboard History"), action: #selector(clearAction), keyEquivalent: "")
        clear.target = self
        return [clear]
    }

    @objc private func clearAction() { clearHistory() }
}
