import AppKit
import Foundation

final class AppModel: ObservableObject {
    @Published var lines: [String] = []
    @Published var message = "Reading the menu bar badge."
    @Published var isError = false
    @Published var busy = false
    @Published var hidden = false
    @Published var needsFullDiskAccess = false

    func openFullDiskAccess() {
        let urls = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles",
        ]
        for raw in urls {
            guard let url = URL(string: raw) else { continue }
            if NSWorkspace.shared.open(url) { return }
        }
    }

    func reload() {
        do {
            let snapshot = try DefaultsPreferenceStore.live().snapshot()
            lines = HushEngine.statusLines(snapshot)
            hidden = snapshot.badgeIsHidden
            if message == "Reading the menu bar badge." {
                message = snapshot.badgeIsHidden
                    ? "The badge is hidden."
                    : "The badge can still appear in the menu bar."
                isError = false
            }
        } catch {
            lines = []
            message = error.localizedDescription
            isError = true
        }
    }

    func hideBadge() {
        run("Hiding the badge…") {
            try HushEngine.hide(using: DefaultsPreferenceStore.live())
        }
    }

    func showBadge() {
        run("Allowing the badge…") {
            try HushEngine.restore(using: DefaultsPreferenceStore.live())
        }
    }

    private func run(_ progress: String, _ work: @escaping () throws -> HushResult) {
        guard !busy else { return }
        busy = true
        isError = false
        needsFullDiskAccess = false
        message = progress
        DispatchQueue.global(qos: .userInitiated).async {
            let outcome = Result { try work() }
            DispatchQueue.main.async {
                self.busy = false
                switch outcome {
                case .success(let result):
                    self.message = result.summary
                    self.isError = false
                case .failure(let error):
                    if case .needsFullDiskAccess = error as? PreferenceError {
                        self.needsFullDiskAccess = true
                    }
                    self.message = HushMessage.text(error)
                    self.isError = true
                    if self.needsFullDiskAccess {
                        self.openFullDiskAccess()
                    }
                }
                self.reload()
            }
        }
    }
}
