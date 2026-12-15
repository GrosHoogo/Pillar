import Charts
import PillarCore
import SwiftUI

struct AIUsageView: View {
    let loader: ClaudeUsageLoader

    var body: some View {
        Form {
            Section("Claude Code (local logs)") {
                switch loader.phase {
                case .idle, .loading:
                    HStack { ProgressView().controlSize(.small); Text("Reading local logs…") }
                case .unavailable(let message):
                    Text(message).foregroundStyle(.secondary)
                case .loaded(let s):
                    LabeledContent("Today", value: s.today.total.formatted())
                    LabeledContent("Last 7 days", value: s.last7Days.total.formatted())
                    Chart(s.days) { day in
                        BarMark(x: .value("Day", day.day, unit: .day), y: .value("Tokens", day.usage.total))
                    }
                    .frame(height: 90)
                    ForEach(s.byModel.sorted { $0.value.total > $1.value.total }, id: \.key) { model, usage in
                        LabeledContent(model, value: usage.total.formatted())
                    }
                }
            }
            Section {
                Text("Tokens read from files on this Mac; nothing leaves your computer. Counts include cache tokens. No cost or rate-limit figures are shown because they are not available in local logs.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Refresh") { loader.reload() }
            }
        }
        .formStyle(.grouped)
        .onAppear { if loader.phase == .idle { loader.reload() } }
    }
}
