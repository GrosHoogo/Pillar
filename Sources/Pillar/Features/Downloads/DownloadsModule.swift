import AppKit
import PillarCore

/// Watches ~/Downloads for browser downloads. Event-driven (kqueue via DispatchSource), no polling.
/// Reports start and completion only — browsers do not expose total size, so no percentage is shown.
@MainActor
final class DownloadsModule: NSObject, PillarModule {
    let descriptor = ModuleDescriptor(
        id: "downloads", name: "Download Alerts", systemImage: "arrow.down.circle",
        summary: "Shows when a download starts and finishes in your Downloads folder. macOS will ask for access to Downloads. Off by default.",
        defaultEnabled: false)

    private static let prefix = "download."
    private var context: ModuleContext?
    private var tracker = DownloadTracker()
    private var source: DispatchSourceFileSystemObject?
    private var debounce: Task<Void, Never>?
    private var finishedURLs: [String: URL] = [:]
    private let directory = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]

    func start(context: ModuleContext) {
        self.context = context
        tracker = DownloadTracker()
        context.activities.registerActionHandler(prefix: Self.prefix) { [weak self] id, action in
            if action == "reveal", let url = self?.finishedURLs[id] { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
        let fd = open(directory.path, O_EVTONLY)
        guard fd >= 0 else {
            context.presentNotice(IslandNotice(title: "Can't watch Downloads", subtitle: "Allow access in System Settings › Privacy & Security › Files and Folders",
                                               systemImage: "exclamationmark.triangle.fill"))
            return
        }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        src.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.scheduleScan() } }
        src.setCancelHandler { close(fd) }
        src.resume()
        source = src
        scan()
    }

    func stop() {
        source?.cancel()
        source = nil
        debounce?.cancel()
        context?.activities.removeActionHandler(prefix: Self.prefix)
        for a in context?.activities.activities ?? [] where a.id.hasPrefix(Self.prefix) { context?.activities.end(id: a.id) }
        finishedURLs = [:]
        context = nil
    }

    private func scheduleScan() {
        debounce?.cancel()
        debounce = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            self?.scan()
        }
    }

    private func scan() {
        guard let context else { return }
        let names = Set((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
        for event in tracker.ingest(names) {
            switch event {
            case .started(let name):
                context.activities.upsert(Activity(
                    id: Self.prefix + name, title: name, subtitle: "Downloading…",
                    iconSystemName: "arrow.down.circle", priority: .normal, expiresAt: Date().addingTimeInterval(6 * 3600)))
            case .completed(let name):
                let url = directory.appendingPathComponent(name)
                finishedURLs[Self.prefix + name] = url
                context.activities.upsert(Activity(
                    id: Self.prefix + name, title: name, subtitle: "Download complete",
                    iconSystemName: "checkmark.circle.fill", progress: 1, priority: .normal,
                    expiresAt: Date().addingTimeInterval(10), state: .completed,
                    actions: [ActivityAction(id: "reveal", title: "Reveal in Finder", systemImage: "folder")]))
                context.presentNotice(IslandNotice(title: "Download complete", subtitle: name, systemImage: "arrow.down.circle.fill"))
            case .cancelled(let name):
                context.activities.end(id: Self.prefix + name)
            }
        }
    }
}
