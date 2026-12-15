import AppKit
import Network
import PillarCore

/// Local developer API on 127.0.0.1:9999. Disabled by default; see PLUGINS.md.
@MainActor
final class LocalAPIModule: NSObject, PillarModule, MenuContributing {
    let descriptor = ModuleDescriptor(
        id: "localapi", name: "Developer API", systemImage: "network",
        summary: "Lets local scripts and plugins publish activities via http://127.0.0.1:9999 with a secret token. Off by default.",
        defaultEnabled: false)

    static let port: UInt16 = 9999
    private var listener: NWListener?
    private var handler: LocalAPIHandler?
    private var open: Set<ObjectIdentifier> = []
    private var connections: [ObjectIdentifier: NWConnection] = [:]
    private let plugins = PluginRegistry()
    private var context: ModuleContext?

    func start(context: ModuleContext) {
        self.context = context
        guard let token = APITokenStore.token() else {
            context.presentNotice(IslandNotice(title: "Developer API unavailable", subtitle: "Could not access the Keychain", systemImage: "exclamationmark.triangle.fill"))
            return
        }
        handler = LocalAPIHandler(token: token, plugins: plugins, activities: context.activities, notify: context.presentNotice)
        do {
            let params = NWParameters.tcp
            params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: Self.port)!)
            let l = try NWListener(using: params)
            l.newConnectionHandler = { [weak self] conn in MainActor.assumeIsolated { self?.accept(conn) } }
            l.stateUpdateHandler = { [weak self] state in
                MainActor.assumeIsolated {
                    if case .failed = state {
                        self?.context?.presentNotice(IslandNotice(title: "Developer API failed", subtitle: "Port \(Self.port) may be in use", systemImage: "exclamationmark.triangle.fill"))
                        self?.listener?.cancel(); self?.listener = nil
                    }
                }
            }
            l.start(queue: .main)
            listener = l
        } catch {
            context.presentNotice(IslandNotice(title: "Developer API failed", subtitle: error.localizedDescription, systemImage: "exclamationmark.triangle.fill"))
        }
    }

    func stop() {
        listener?.cancel(); listener = nil
        connections.values.forEach { $0.cancel() }
        connections = [:]
        handler = nil
        for a in context?.activities.activities ?? [] where a.id.hasPrefix("plugin.") { context?.activities.end(id: a.id) }
        context = nil
    }

    // MARK: Connections

    private static let maxConnections = 16

    private func accept(_ conn: NWConnection) {
        guard connections.count < Self.maxConnections else { conn.cancel(); return }
        let id = ObjectIdentifier(conn)
        connections[id] = conn
        conn.stateUpdateHandler = { [weak self] state in
            if case .cancelled = state { MainActor.assumeIsolated { self?.connections[id] = nil } }
            if case .failed = state { conn.cancel() }
        }
        conn.start(queue: .main)
        // Slow-loris guard: drop connections that have not finished a request in 5 s.
        Task { [weak conn] in try? await Task.sleep(for: .seconds(5)); conn?.cancel() }
        receive(on: conn, buffer: Data())
    }

    private func receive(on conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            MainActor.assumeIsolated {
                guard let self else { conn.cancel(); return }
                var buf = buffer
                if let data { buf.append(data) }
                switch HTTPParser.parse(buf) {
                case .incomplete:
                    if error != nil || isComplete { conn.cancel() } else { self.receive(on: conn, buffer: buf) }
                case .invalid(let status):
                    self.send(HTTPResponse.error(status, "invalid request"), on: conn)
                case .complete(let request):
                    self.send(self.handler?.handle(request) ?? .error(503, "unavailable"), on: conn)
                }
            }
        }
    }

    private func send(_ response: HTTPResponse, on conn: NWConnection) {
        conn.send(content: response.serialized(), contentContext: .finalMessage, isComplete: true,
                  completion: .contentProcessed { _ in conn.cancel() })
    }

    // MARK: Menu

    func menuItems() -> [NSMenuItem] {
        let copy = NSMenuItem(title: L10n.tr("Copy Developer API Token"), action: #selector(copyToken), keyEquivalent: "")
        copy.target = self
        let regen = NSMenuItem(title: L10n.tr("Regenerate Developer API Token"), action: #selector(regenerate), keyEquivalent: "")
        regen.target = self
        return [copy, regen]
    }

    @objc private func copyToken() {
        guard let token = APITokenStore.token() else { return }
        NSPasteboard.general.clearContents()
        // Mark as concealed so clipboard managers (including Pillar's) do not record the secret.
        NSPasteboard.general.setString(token, forType: .string)
        NSPasteboard.general.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
    }

    @objc private func regenerate() {
        guard let context else { return }
        _ = APITokenStore.regenerate()
        stop()
        start(context: context)
    }
}
