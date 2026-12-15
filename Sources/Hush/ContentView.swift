import SwiftUI

struct ContentView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Hush")
                    .font(Theme.title)
                    .foregroundStyle(Theme.ink)
                Text("System & App Protection Override")
                    .font(Theme.section)
                    .foregroundStyle(Theme.accent)
            }

            Text("Hides the menu bar badge while one app is controlling another. Apps keep the access you already gave them.")
                .font(Theme.body)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 4) {
                if model.lines.isEmpty {
                    Text("No reading yet.")
                        .font(Theme.mono)
                        .foregroundStyle(Theme.muted)
                } else {
                    ForEach(model.lines, id: \.self) { line in
                        Text(line)
                            .font(Theme.mono)
                            .foregroundStyle(Theme.ink)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            ScrollView {
                Text(model.message)
                    .font(Theme.body)
                    .foregroundStyle(model.isError ? Theme.danger : Theme.ink)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 52)

            HStack(spacing: 10) {
                Button(model.busy ? "Working…" : "Hide the badge") {
                    model.hideBadge()
                }
                .keyboardShortcut("b", modifiers: [.command, .shift])
                .disabled(model.busy)

                Button("Show the badge") {
                    model.showBadge()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(model.busy)
            }
            .buttonStyle(.borderedProminent)

            if model.needsFullDiskAccess {
                Button("Open Full Disk Access") {
                    model.openFullDiskAccess()
                }
                .buttonStyle(.bordered)
            } else {
                Text("The menu bar blinks once. If the badge remains, hold Command and drag it off the bar.")
                    .font(Theme.small)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.bg)
    }
}
