import AppKit
import Observation
import PillarCore
import SwiftUI

@MainActor
@Observable
final class PaletteModel {
    var query = "" { didSet { refresh() } }
    private(set) var results: [PaletteResult] = []
    var selection = 0
    let engine: PaletteEngine
    @ObservationIgnored var dismiss: () -> Void = {}

    init(engine: PaletteEngine) { self.engine = engine }

    func refresh() {
        results = engine.search(query)
        selection = 0
    }

    func move(_ delta: Int) {
        guard !results.isEmpty else { return }
        selection = min(max(selection + delta, 0), results.count - 1)
    }

    func run(index: Int? = nil) {
        let i = index ?? selection
        guard results.indices.contains(i) else { return }
        let action = results[i].action
        dismiss()
        action()
    }
}

/// Key-capable but non-activating panel for the command palette.
final class PalettePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class PaletteController {
    private let model: PaletteModel
    private let panel: PalettePanel
    private var hotKey: HotKey?
    private var resignObserver: NSObjectProtocol?

    init(engine: PaletteEngine) {
        model = PaletteModel(engine: engine)
        panel = PalettePanel(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 420),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: PaletteView(model: model))
        model.dismiss = { [weak self] in self?.hide() }
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.hide() } }
        // ⌃⌥K
        hotKey = HotKey(keyCode: kVK_ANSI_K, modifiers: controlKey | optionKey) { [weak self] in self?.toggle() }
    }

    var isHotKeyRegistered: Bool { hotKey != nil }

    func toggle() { panel.isVisible ? hide() : show() }

    func show(query: String = "") {
        model.query = query
        model.refresh()
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        if let f = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: f.midX - panel.frame.width / 2, y: f.maxY - panel.frame.height - f.height * 0.18))
        }
        panel.makeKeyAndOrderFront(nil)
    }

    func hide() { panel.orderOut(nil) }
}

import Carbon.HIToolbox

struct PaletteView: View {
    @Bindable var model: PaletteModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search commands, apps, math, “g query”, “cb” for clipboard…", text: $model.query)
                    .textFieldStyle(.plain).font(.system(size: 20))
                    .focused($focused)
                    .onSubmit { model.run() }
                    .onMoveCommand { dir in
                        if dir == .down { model.move(1) } else if dir == .up { model.move(-1) }
                    }
                    .onKeyPress(characters: CharacterSet(charactersIn: "123456789"), phases: .down) { press in
                        guard press.modifiers.contains(.command), let n = Int(press.characters) else { return .ignored }
                        model.run(index: n - 1)
                        return .handled
                    }
            }
            .padding(16)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(model.results.enumerated()), id: \.element.id) { index, result in
                            row(result, index: index).id(index)
                        }
                    }
                    .padding(8)
                }
                .onChange(of: model.selection) { _, new in proxy.scrollTo(new) }
            }
            if model.results.isEmpty && !model.query.isEmpty {
                Text("No results").foregroundStyle(.secondary).padding(24)
            }
        }
        .frame(width: 640, height: 420, alignment: .top)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.12)))
        .onAppear { focused = true }
        .onExitCommand { model.dismiss() }
    }

    private func row(_ r: PaletteResult, index: Int) -> some View {
        HStack(spacing: 12) {
            Group {
                if let path = r.iconFilePath {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable()
                } else {
                    Image(systemName: r.systemImage).resizable().scaledToFit().padding(5).foregroundStyle(.secondary)
                }
            }
            .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(r.title).font(.system(size: 14, weight: .medium)).lineLimit(1)
                if let s = r.subtitle, !s.isEmpty { Text(s).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer()
            if index < 9 { Text("⌘\(index + 1)").font(.caption).foregroundStyle(.tertiary) }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(index == model.selection ? Color.accentColor.opacity(0.25) : .clear,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { model.run(index: index) }
    }
}
