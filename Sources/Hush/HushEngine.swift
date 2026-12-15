import Foundation

enum HushEngine {
    static let dragHint = "The menu bar blinks once. If the badge is still there, hold Command and drag it off the bar."

    static func hide(using store: PreferenceStore) throws -> HushResult {
        let before = try store.snapshot()
        if before.badgeIsHidden {
            return HushResult(changed: false, summary: "The badge is already hidden.", backupPath: nil)
        }

        let items = try store.readTrackedApplications()
        let next = try TrackedApplications.hiding(items)
        let write = try store.writeTrackedApplications(next)
        let backup = write.backup
        do {
            try store.writeVisibility(.hidden, currentHost: true)
            try store.writeVisibility(.hidden, currentHost: false)
            try store.setLiveActivity(0)
        } catch {
            _ = try? store.writeTrackedApplications(items)
            try? store.writeVisibility(before.thisMac, currentHost: true)
            try? store.writeVisibility(before.everyMac, currentHost: false)
            try? restoreLiveActivity(using: store, value: before.liveActivity)
            throw error
        }
        try store.restartMenuBarAgent()

        var summary = "The badge is set to stay off the menu bar. Apps keep the access you already gave them. \(dragHint)"
        if let backup {
            summary += " A copy of the previous Control Center preferences is at \(backup.path)."
        }
        return HushResult(changed: true, summary: summary, backupPath: backup?.path)
    }

    static func restore(using store: PreferenceStore) throws -> HushResult {
        let before = try store.snapshot()
        if before.badgeIsShown {
            return HushResult(
                changed: false,
                summary: "The badge is already using the macOS default, so it can appear in the menu bar.",
                backupPath: nil
            )
        }

        let items = try store.readTrackedApplications()
        let next = try TrackedApplications.restoring(items)
        let write = try store.writeTrackedApplications(next)
        let backup = write.backup
        do {
            try store.deleteVisibility(currentHost: true)
            try store.deleteVisibility(currentHost: false)
            try store.removeLiveActivity()
        } catch {
            _ = try? store.writeTrackedApplications(items)
            try? store.writeVisibility(before.thisMac, currentHost: true)
            try? store.writeVisibility(before.everyMac, currentHost: false)
            try? restoreLiveActivity(using: store, value: before.liveActivity)
            throw error
        }
        try store.restartMenuBarAgent()

        var summary = "The badge can appear in the menu bar again. The menu bar blinks once. macOS shows it the next time an app uses System & App Protection Override."
        if let backup {
            summary += " A copy of the previous Control Center preferences is at \(backup.path)."
        }
        return HushResult(changed: true, summary: summary, backupPath: backup?.path)
    }

    private static func restoreLiveActivity(using store: PreferenceStore, value: Int?) throws {
        if let value {
            try store.setLiveActivity(value)
        } else {
            try store.removeLiveActivity()
        }
    }

    static func statusLines(_ snapshot: HushSnapshot) -> [String] {
        [
            "macOS \(snapshot.macosVersion)",
            "Menu bar record: \(trackingLabel(snapshot.tracking))",
            "This Mac’s status item: \(visibilityLabel(snapshot.thisMac))",
            "Account status item: \(visibilityLabel(snapshot.everyMac))",
            "Live Activity: \(liveActivityLabel(snapshot.liveActivity))",
            "Old feature flag: \(featureFlagLabel(snapshot.featureFlagEnabled))",
            "Indicator process: \(snapshot.agentRunning ? "Running" : "Not running")",
        ]
    }

    static func trackingLabel(_ tracking: TrackedApplications.Tracking) -> String {
        switch tracking {
        case .absent: return "Not listed"
        case .allowed: return "Allowed in the menu bar"
        case .blocked: return "Kept out of the menu bar"
        }
    }

    static func visibilityLabel(_ flags: VisibilityFlags) -> String {
        if flags.isHidden { return "Hidden" }
        if flags.isUnset { return "Not set" }
        var parts: [String] = []
        switch flags.statusItem {
        case true: parts.append("menu item showing")
        case false: parts.append("menu item hidden")
        case nil: break
        }
        switch flags.controlCenterItem {
        case true: parts.append("Control Center item showing")
        case false: parts.append("Control Center item hidden")
        case nil: break
        }
        return parts.joined(separator: ", ")
    }

    static func liveActivityLabel(_ value: Int?) -> String {
        switch value {
        case nil: return "Not set"
        case 0: return "Off"
        default: return "On"
        }
    }

    static func featureFlagLabel(_ enabled: Bool?) -> String {
        switch enabled {
        case nil: return "Unreadable"
        case false: return "Off, and macOS 27.3 no longer honors it"
        case true: return "On"
        }
    }
}

enum HushMessage {
    static func text(_ error: Error) -> String {
        if let localized = error as? LocalizedError, let description = localized.errorDescription {
            return description
        }
        return error.localizedDescription
    }
}
