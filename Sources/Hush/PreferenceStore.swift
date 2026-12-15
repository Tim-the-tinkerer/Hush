import Foundation

struct VisibilityFlags: Equatable {
    var statusItem: Bool?
    var controlCenterItem: Bool?

    static let hidden = VisibilityFlags(statusItem: false, controlCenterItem: false)

    var isHidden: Bool {
        statusItem == false && controlCenterItem == false
    }

    var isUnset: Bool {
        statusItem == nil && controlCenterItem == nil
    }
}

struct HushSnapshot: Equatable {
    var macosVersion: String
    var featureFlagEnabled: Bool?
    var liveActivity: Int?
    var thisMac: VisibilityFlags
    var everyMac: VisibilityFlags
    var tracking: TrackedApplications.Tracking
    var agentRunning: Bool

    var badgeIsHidden: Bool {
        tracking == .blocked
            && thisMac.isHidden
            && everyMac.isHidden
            && liveActivity == 0
    }

    var badgeIsShown: Bool {
        tracking != .blocked
            && thisMac.isUnset
            && everyMac.isUnset
            && liveActivity == nil
    }
}

struct HushResult: Equatable {
    var changed: Bool
    var summary: String
    var backupPath: String?
}

protocol PreferenceStore {
    func snapshot() throws -> HushSnapshot
    func writeTrackedApplications(_ items: [Any]) throws -> TrackedWrite
    func readTrackedApplications() throws -> [Any]
    func writeVisibility(_ flags: VisibilityFlags, currentHost: Bool) throws
    func deleteVisibility(currentHost: Bool) throws
    func setLiveActivity(_ value: Int) throws
    func removeLiveActivity() throws
    func restartMenuBarAgent() throws
}

struct TrackedWrite: Equatable {
    var backup: URL?
    var usedAdministrator: Bool
}

enum PreferenceError: Error, CustomStringConvertible, LocalizedError {
    case commandFailed(String)
    case needsFullDiskAccess
    case unexpectedList

    var errorDescription: String? { description }

    var description: String {
        switch self {
        case .commandFailed(let message):
            return message
        case .needsFullDiskAccess:
            return "macOS is blocking Hush from changing Control Center. Turn on Full Disk Access for Hush, quit Hush, and open it again."
        case .unexpectedList:
            return "Control Center’s menu bar list could not be read back."
        }
    }
}

/// Reads and writes the user-level preferences that own the indicator.
/// Defaults domains are injectable so the self-test can use temporary files.
struct DefaultsPreferenceStore: PreferenceStore {
    var controlCenterDomain: String
    var agentDomain: String
    var liveActivityDomain: String
    var featureFlagDomain: String
    var versionProvider: () -> String
    var agentRunningProvider: () -> Bool
    var menuBarRestarter: () throws -> Void

    static func live() -> DefaultsPreferenceStore {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return DefaultsPreferenceStore(
            controlCenterDomain: "\(home)/Library/Group Containers/group.com.apple.controlcenter/Library/Preferences/group.com.apple.controlcenter",
            agentDomain: "com.apple.accessibility.AXVisualSupportAgent",
            liveActivityDomain: "com.apple.liveactivitiesd",
            featureFlagDomain: "/Library/Preferences/FeatureFlags/Domain/TCC",
            versionProvider: {
                let url = URL(fileURLWithPath: "/System/Library/CoreServices/SystemVersion.plist")
                guard let data = try? Data(contentsOf: url),
                      let root = try? PlistValue.decode(data) as? [String: Any],
                      let version = root["ProductVersion"] as? String
                else { return "unknown" }
                return version
            },
            agentRunningProvider: {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
                process.arguments = ["-x", "AXVisualSupportAgent"]
                process.standardOutput = Pipe()
                process.standardError = Pipe()
                do {
                    try process.run()
                    process.waitUntilExit()
                    return process.terminationStatus == 0
                } catch {
                    return false
                }
            },
            menuBarRestarter: {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
                process.arguments = ["MenuBarAgent"]
                process.standardOutput = Pipe()
                process.standardError = Pipe()
                try process.run()
                process.waitUntilExit()
                // 1 means the agent was not running. launchd starts it again either way.
                if process.terminationStatus != 0 && process.terminationStatus != 1 {
                    throw PreferenceError.commandFailed("Menu Bar Agent did not restart (exit \(process.terminationStatus)).")
                }
            }
        )
    }

    func snapshot() throws -> HushSnapshot {
        HushSnapshot(
            macosVersion: versionProvider(),
            featureFlagEnabled: readFeatureFlag(),
            liveActivity: readLiveActivity(),
            thisMac: try readVisibility(currentHost: true),
            everyMac: try readVisibility(currentHost: false),
            tracking: TrackedApplications.tracking(in: try readTrackedApplications()),
            agentRunning: agentRunningProvider()
        )
    }

    func readTrackedApplications() throws -> [Any] {
        guard let root = try exportDomain(controlCenterDomain, currentHost: false) else { return [] }
        guard let data = root["trackedApplications"] as? Data else { return [] }
        guard let items = try PlistValue.decode(data) as? [Any] else {
            throw PreferenceError.unexpectedList
        }
        return items
    }

    func writeTrackedApplications(_ items: [Any]) throws -> TrackedWrite {
        let current = try readTrackedApplications()
        if Self.sameMenuBarList(items, current) {
            return TrackedWrite(backup: nil, usedAdministrator: false)
        }
        let backup = try backupControlCenter()
        let blob = try PlistValue.encode(items, format: .binary)
        let hex = blob.map { String(format: "%02x", $0) }.joined()
        let result = try runDefaults(["write", controlCenterDomain, "trackedApplications", "-data", hex])
        if result.status == 0 {
            return TrackedWrite(backup: backup, usedAdministrator: false)
        }
        if result.stderr.contains("Could not write domain") {
            throw PreferenceError.needsFullDiskAccess
        }
        throw PreferenceError.commandFailed(result.stderr.isEmpty ? "Could not write the Control Center menu bar list." : result.stderr)
    }

    private static func sameMenuBarList(_ expected: [Any], _ actual: [Any]) -> Bool {
        guard let expectedIDs = try? TrackedApplications.orderedBundleIDs(expected),
              let actualIDs = try? TrackedApplications.orderedBundleIDs(actual)
        else { return false }
        return expectedIDs == actualIDs
            && TrackedApplications.tracking(in: expected) == TrackedApplications.tracking(in: actual)
    }

    func writeVisibility(_ flags: VisibilityFlags, currentHost: Bool) throws {
        try applyVisibility(Self.statusItemKey, flags.statusItem, currentHost: currentHost)
        try applyVisibility(Self.controlCenterItemKey, flags.controlCenterItem, currentHost: currentHost)
    }

    func deleteVisibility(currentHost: Bool) throws {
        try deleteKey(Self.statusItemKey, currentHost: currentHost)
        try deleteKey(Self.controlCenterItemKey, currentHost: currentHost)
    }

    func setLiveActivity(_ value: Int) throws {
        let result = try runDefaults([
            "write", liveActivityDomain, "AppAuthorizationRecords",
            "-dict-add", TrackedApplications.agentBundleID, "-bool", value == 0 ? "false" : "true",
        ])
        guard result.status == 0 else {
            throw PreferenceError.commandFailed(result.stderr.isEmpty ? "Could not update the Live Activity setting." : result.stderr)
        }
    }

    func removeLiveActivity() throws {
        guard var root = try exportDomain(liveActivityDomain, currentHost: false) else { return }
        var records = root["AppAuthorizationRecords"] as? [String: Any] ?? [:]
        guard records[TrackedApplications.agentBundleID] != nil else { return }
        records.removeValue(forKey: TrackedApplications.agentBundleID)
        root["AppAuthorizationRecords"] = records
        let xml = try PlistValue.encode(root, format: .xml)
        let result = try runDefaults(["import", liveActivityDomain, "-"], input: xml)
        guard result.status == 0 else {
            throw PreferenceError.commandFailed(result.stderr.isEmpty ? "Could not restore the Live Activity setting." : result.stderr)
        }
    }

    func restartMenuBarAgent() throws {
        try menuBarRestarter()
    }

    static let statusItemKey = "NSStatusItem Visible Item-0"
    static let controlCenterItemKey = "NSStatusItem VisibleCC Item-0"

    private func readVisibility(currentHost: Bool) throws -> VisibilityFlags {
        let root = try exportDomain(agentDomain, currentHost: currentHost) ?? [:]
        return VisibilityFlags(
            statusItem: root[Self.statusItemKey].flatMap { PlistValue.boolean($0) },
            controlCenterItem: root[Self.controlCenterItemKey].flatMap { PlistValue.boolean($0) }
        )
    }

    private func readLiveActivity() -> Int? {
        guard let root = try? exportDomain(liveActivityDomain, currentHost: false),
              let records = root["AppAuthorizationRecords"] as? [String: Any],
              let value = records[TrackedApplications.agentBundleID]
        else { return nil }
        if let flag = PlistValue.boolean(value) { return flag ? 1 : 0 }
        return PlistValue.integer(value)
    }

    private func readFeatureFlag() -> Bool? {
        guard let root = try? exportDomain(featureFlagDomain, currentHost: false),
              let record = root["AX_TRANSPARENCY_INDICATOR"] as? [String: Any],
              let enabled = record["Enabled"]
        else { return nil }
        return PlistValue.boolean(enabled)
    }

    private func applyVisibility(_ key: String, _ value: Bool?, currentHost: Bool) throws {
        if let value {
            try writeBool(key, value, currentHost: currentHost)
        } else {
            try deleteKey(key, currentHost: currentHost)
        }
    }

    private func writeBool(_ key: String, _ value: Bool, currentHost: Bool) throws {
        var args = ["write", agentDomain, key, "-bool", value ? "true" : "false"]
        if currentHost {
            args.insert("-currentHost", at: 0)
        }
        let result = try runDefaults(args)
        guard result.status == 0 else {
            throw PreferenceError.commandFailed(result.stderr.isEmpty ? "Could not write \(key)." : result.stderr)
        }
    }

    private func deleteKey(_ key: String, currentHost: Bool) throws {
        var args = ["delete", agentDomain, key]
        if currentHost {
            args.insert("-currentHost", at: 0)
        }
        let result = try runDefaults(args)
        if result.status == 0 { return }
        let missing = result.stderr.contains("not found") || result.stderr.contains("does not exist")
        if missing { return }
        throw PreferenceError.commandFailed(result.stderr.isEmpty ? "Could not delete \(key)." : result.stderr)
    }

    private func exportDomain(_ domain: String, currentHost: Bool) throws -> [String: Any]? {
        var args = ["export", domain, "-"]
        if currentHost {
            args.insert("-currentHost", at: 0)
        }
        let result = try runDefaults(args)
        if result.status != 0 { return nil }
        guard !result.stdout.isEmpty else { return [:] }
        let decoded = try PlistValue.decode(result.stdout)
        return decoded as? [String: Any] ?? [:]
    }

    private func backupControlCenter() throws -> URL? {
        let exported = try runDefaults(["export", controlCenterDomain, "-"])
        guard exported.status == 0, !exported.stdout.isEmpty else { return nil }
        let folder = backupFolder()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let millis = Int(Date().timeIntervalSince1970 * 1000)
        var destination = folder.appendingPathComponent("controlcenter-\(millis).plist")
        if FileManager.default.fileExists(atPath: destination.path) {
            destination = folder.appendingPathComponent("controlcenter-\(millis)-\(UUID().uuidString.prefix(4)).plist")
        }
        try exported.stdout.write(to: destination)
        return destination
    }

    private func backupFolder() -> URL {
        let live = "/Library/Group Containers/group.com.apple.controlcenter/"
        if controlCenterDomain.contains(live) {
            return FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/Hush/backups", isDirectory: true)
        }
        return URL(fileURLWithPath: controlCenterDomain)
            .deletingLastPathComponent()
            .appendingPathComponent("backups", isDirectory: true)
    }

    private struct CommandResult {
        var status: Int32
        var stdout: Data
        var stderr: String
    }

    private func runCommand(_ executable: String, _ arguments: [String]) throws -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        try process.run()
        let stdout = out.fileHandleForReading.readDataToEndOfFile()
        let stderrData = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let stderr = String(data: stderrData, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return CommandResult(status: process.terminationStatus, stdout: stdout, stderr: stderr)
    }

    private func runDefaults(_ arguments: [String], input: Data? = nil) throws -> CommandResult {
        if input != nil {
            return try runDefaultsWriting(arguments, input: input)
        }
        return try runCommand("/usr/bin/defaults", arguments)
    }

    private func runDefaultsWriting(_ arguments: [String], input: Data?) throws -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        process.arguments = arguments
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        if let input {
            let stdin = Pipe()
            process.standardInput = stdin
            try process.run()
            stdin.fileHandleForWriting.write(input)
            stdin.fileHandleForWriting.closeFile()
        } else {
            try process.run()
        }
        let stdout = out.fileHandleForReading.readDataToEndOfFile()
        let stderrData = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let stderr = String(data: stderrData, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return CommandResult(status: process.terminationStatus, stdout: stdout, stderr: stderr)
    }
}
