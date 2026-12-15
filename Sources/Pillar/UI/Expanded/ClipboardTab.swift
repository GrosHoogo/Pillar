import AppKit
import PillarCore
import SwiftUI

/// Clipboard history: search, typed rows with numbered ⌘1–9 shortcuts, pinning and clearing.
struct ClipboardTab: View {
    let viewModel: IslandViewModel
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !viewModel.clipboardOn {
                disabledState
            } else {
                header
                searchField
                list
            }
        }
        .padding(.horizontal, 6)
    }

    private var disabledState: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Clipboard history").font(.system(size: 15, weight: .bold))
            Text("Pillar can remember what you copy so you can search and copy it again. It is off by default, stays on your Mac, and skips password managers and concealed copies.")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
            Button { viewModel.enableClipboard() } label: {
                Text("Turn on clipboard history").font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 14).padding(.vertical, 7).glassCapsule()
            }.buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var header: some View {
        let all = viewModel.clipboard.items.count
        return HStack(spacing: 8) {
            Text("Clipboard").font(.system(size: 17, weight: .bold))
            Text("\(all)").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                .padding(.horizontal, 8).padding(.vertical, 3).background(.white.opacity(0.12), in: Capsule())
            Spacer()
            Text("⌘1–9 to copy").font(.system(size: 12)).foregroundStyle(.white.opacity(0.45))
            Button { viewModel.clipboard.clear() } label: {
                Text("Clear").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 12).padding(.vertical, 6).glassCapsule()
            }.buttonStyle(.plain)
        }
    }

    private var searchField: some View {
        @Bindable var vm = viewModel
        return HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.white.opacity(0.45))
            if GlassRendering.flat {
                Text("Search clipboard").font(.system(size: 14)).foregroundStyle(.white.opacity(0.4))   // README renders cannot draw TextField
                Spacer(minLength: 0)
            } else {
                TextField("Search clipboard", text: $vm.clipboardQuery)
                    .textFieldStyle(.plain).font(.system(size: 14))
                    .focused($searchFocused)
                    .onSubmit { viewModel.copyClipboardRow(0) }
            }
            if !viewModel.clipboardQuery.isEmpty {
                Button { viewModel.clipboardQuery = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.4))
                }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12).frame(height: 34)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture {
            viewModel.setKeyboardInput(true)
            searchFocused = true
        }
        .onChange(of: searchFocused) { _, focused in if !focused { viewModel.setKeyboardInput(false) } }
        .onExitCommand { searchFocused = false }
    }

    private var list: some View {
        let rows = viewModel.clipboard.results(matching: viewModel.clipboardQuery)
        return Group {
            if rows.isEmpty {
                Text(viewModel.clipboardQuery.isEmpty ? "Nothing copied yet." : "No matches.")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.5)).padding(.top, 6)
                Spacer(minLength: 0)
            } else {
                if GlassRendering.flat {
                    // README renders cannot draw ScrollView: plain stack of the first rows.
                    VStack(spacing: 2) {
                        ForEach(Array(rows.prefix(5).enumerated()), id: \.element.id) { index, item in
                            ClipboardRow(item: item, number: index + 1, copied: false) {}
                        }
                    }
                    Spacer(minLength: 0)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(rows.prefix(50).enumerated()), id: \.element.id) { index, item in
                                ClipboardRow(item: item, number: index < 9 ? index + 1 : nil,
                                             copied: viewModel.lastCopiedID == item.id) { viewModel.copy(item) }
                                    .contextMenu {
                                        Button(item.isPinned ? "Unpin" : "Pin") { viewModel.clipboard.togglePinned(id: item.id) }
                                        Button("Delete", role: .destructive) { viewModel.clipboard.remove(id: item.id) }
                                    }
                            }
                        }
                    }
                    .scrollIndicators(.never)
                }
            }
        }
    }
}

struct ClipboardRow: View {
    let item: ClipboardItem
    let number: Int?
    let copied: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                badge
                if item.kind == .image { thumbnail }
                content
                Spacer(minLength: 8)
                if item.isPinned { Image(systemName: "pin.fill").font(.system(size: 10)).foregroundStyle(.orange) }
                trailing
            }
            .padding(.horizontal, 10).padding(.vertical, item.kind == .image ? 8 : 6)
            .frame(minHeight: 46)
            .background(hovering ? Color.white.opacity(0.09) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .foregroundStyle(.white)
    }

    private var badge: some View {
        let style = Self.style(for: item)
        return ZStack {
            Circle().fill(style.color.opacity(0.28))
            if item.kind == .color, let c = Color(hex: item.text) {
                Circle().fill(c)
            } else {
                Image(systemName: style.symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(style.color)
            }
        }
        .frame(width: 34, height: 34)
    }

    private var thumbnail: some View {
        Group {
            if let data = item.imageData, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Color.white.opacity(0.1)
            }
        }
        .frame(width: 58, height: 58)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(.white.opacity(0.15), lineWidth: 0.5))
    }

    @ViewBuilder
    private var content: some View {
        if item.kind == .image {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.text).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                HStack(spacing: 6) {
                    Text(item.sourceApp ?? "Image").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
                    if item.recognizedText != nil {
                        Text("TEXT").font(.system(size: 10, weight: .bold)).foregroundStyle(.cyan)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(Color.cyan.opacity(0.18), in: Capsule())
                    }
                }
            }
        } else {
            Text(Self.preview(item)).font(.system(size: 14)).lineLimit(1)
        }
    }

    @ViewBuilder
    private var trailing: some View {
        if copied {
            Text("Copied").font(.system(size: 11, weight: .semibold)).foregroundStyle(.green)
        } else if let number {
            Text("\(number)").font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundStyle(.white.opacity(0.55))
                .frame(width: 24, height: 22).background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }

    private static func preview(_ item: ClipboardItem) -> String {
        switch item.kind {
        case .file: return item.text.split(separator: "\n").map { ($0 as NSString).lastPathComponent }.joined(separator: ", ")
        default: return String(item.text.prefix(120)).replacingOccurrences(of: "\n", with: " ⏎ ")
        }
    }

    private static func style(for item: ClipboardItem) -> (symbol: String, color: Color) {
        switch item.kind {
        case .text: ("text.alignleft", .gray)
        case .url: ("link", .blue)
        case .email: ("envelope.fill", .teal)
        case .color: ("paintpalette.fill", .purple)
        case .image: ("photo.fill", .purple)
        case .file: ("doc.fill", .orange)
        }
    }
}

extension Color {
    /// `#RGB`, `#RRGGBB` or `#RRGGBBAA`; `nil` for anything else (e.g. `rgb(...)`).
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.hasPrefix("#") else { return nil }
        s.removeFirst()
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        guard s.count == 6 || s.count == 8, let v = UInt64(s, radix: 16) else { return nil }
        let hasAlpha = s.count == 8
        let r = Double((v >> (hasAlpha ? 24 : 16)) & 0xFF) / 255
        let g = Double((v >> (hasAlpha ? 16 : 8)) & 0xFF) / 255
        let b = Double((v >> (hasAlpha ? 8 : 0)) & 0xFF) / 255
        let a = hasAlpha ? Double(v & 0xFF) / 255 : 1
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}
