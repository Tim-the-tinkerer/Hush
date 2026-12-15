import Foundation

enum SelfTest {
    static func run() -> Int32 {
        do {
            try testPairEdits()
            try testRefusesABrokenList()
            try testEngineSkipsASecondChange()
            try testDefaultsRoundTrip()
            print("Hush self-test passed")
            return 0
        } catch {
            fputs("Hush self-test failed: \(HushMessage.text(error))\n", stderr)
            return 1
        }
    }

    private static func testPairEdits() throws {
        let keeper = sampleKeeper()
        let hidden = try TrackedApplications.hiding([keeper.identity, keeper.settings])
        try expect(TrackedApplications.tracking(in: hidden) == .blocked, "hide blocks the indicator")
        try expect(TrackedApplications.bundleID(hidden[0]) == TrackedApplications.agentBundleID, "indicator is listed first")
        try expect(TrackedApplications.orderedBundleIDs(hidden) == [TrackedApplications.agentBundleID, "com.example.keeper"], "other apps stay in order")

        let shown = try TrackedApplications.restoring(hidden)
        try expect(TrackedApplications.tracking(in: shown) == .absent, "restore removes the indicator")
        try expect(relativePath(in: shown[1]) == "file:///tmp/Keeper", "another app’s menu bar path stays")

        let already = try TrackedApplications.hiding(hidden)
        try expect(TrackedApplications.orderedBundleIDs(already).filter { $0 == TrackedApplications.agentBundleID }.count == 1, "hiding twice does not duplicate the indicator")
    }

    private static func testRefusesABrokenList() throws {
        do {
            _ = try TrackedApplications.hiding([["bundle": ["_0": "com.example.only"]]])
            throw TestFailure("an odd menu bar list was accepted")
        } catch let error as TrackedApplications.EditError {
            guard case .oddCount(1) = error else { throw TestFailure("odd list produced \(error)") }
        }
    }

    private static func testEngineSkipsASecondChange() throws {
        let store = MemoryStore()
        store.items = [sampleKeeper().identity, sampleKeeper().settings]
        let first = try HushEngine.hide(using: store)
        try expect(first.changed, "first hide changes the badge")
        try expect(store.restarts == 1, "first hide restarts the menu bar")
        let second = try HushEngine.hide(using: store)
        try expect(!second.changed, "second hide leaves the badge alone")
        try expect(store.restarts == 1, "second hide does not blink the menu bar")
        let restored = try HushEngine.restore(using: store)
        try expect(restored.changed, "restore puts the badge back")
        try expect(store.snapshot().badgeIsShown, "restore clears the Hush settings")
        let again = try HushEngine.restore(using: store)
        try expect(!again.changed, "a second restore does nothing")
        try expect(store.restarts == 2, "the extra restore does not blink the menu bar")
    }

    private static func testDefaultsRoundTrip() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("hush-selftest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let agent = "com.tim.hush.selftest.\(UUID().uuidString)"
        let live = "com.tim.hush.selftest.live.\(UUID().uuidString)"
        defer {
            try? FileManager.default.removeItem(at: root)
            deleteDomain(agent)
            deleteDomain(live)
        }

        var restarts = 0
        let store = DefaultsPreferenceStore(
            controlCenterDomain: root.appendingPathComponent("controlcenter").path,
            agentDomain: agent,
            liveActivityDomain: live,
            featureFlagDomain: root.appendingPathComponent("TCC").path,
            versionProvider: { "27.3" },
            agentRunningProvider: { true },
            menuBarRestarter: { restarts += 1 }
        )

        let flag: [String: Any] = ["AX_TRANSPARENCY_INDICATOR": ["Enabled": false]]
        try PlistValue.encode(flag, format: .binary).write(to: root.appendingPathComponent("TCC.plist"))

        let keeper = sampleKeeper()
        _ = try store.writeTrackedApplications([keeper.identity, keeper.settings])

        let hidden = try HushEngine.hide(using: store)
        try expect(hidden.changed, "defaults hide changes the badge")
        try expect(restarts == 1, "defaults hide restarts the menu bar once")
        let after = try store.snapshot()
        try expect(after.badgeIsHidden, "defaults hide is visible to a fresh read")
        try expect(after.featureFlagEnabled == false, "feature flag still reads")
        let items = try store.readTrackedApplications()
        try expect(relativePath(in: items[3]) == "file:///tmp/Keeper", "defaults kept the other app")

        let shown = try HushEngine.restore(using: store)
        try expect(shown.changed, "defaults restore changes the badge")
        let restored = try store.snapshot()
        try expect(restored.badgeIsShown, "defaults restore returns to the macOS default")
        try expect(TrackedApplications.orderedBundleIDs(try store.readTrackedApplications()) == ["com.example.keeper"], "defaults restore keeps the other app")
    }

    private static func sampleKeeper() -> (identity: [String: Any], settings: [String: Any]) {
        let identity: [String: Any] = ["bundle": ["_0": "com.example.keeper"]]
        let settings: [String: Any] = [
            "isAllowed": true,
            "location": identity,
            "menuItemLocations": [[
                "adhocBinary": ["_0": ["relative": "file:///tmp/Keeper"]],
            ]],
        ]
        return (identity, settings)
    }

    private static func relativePath(in settings: Any) -> String? {
        guard let dict = settings as? [String: Any],
              let locations = dict["menuItemLocations"] as? [Any],
              let first = locations.first as? [String: Any],
              let adhoc = first["adhocBinary"] as? [String: Any],
              let payload = adhoc["_0"] as? [String: Any],
              let relative = payload["relative"] as? String
        else { return nil }
        return relative
    }

    private static func expect(_ condition: Bool, _ label: String) throws {
        if !condition { throw TestFailure(label) }
    }

    private static func deleteDomain(_ domain: String) {
        for arguments in [
            ["/usr/bin/defaults", "delete", domain],
            ["/usr/bin/defaults", "-currentHost", "delete", domain],
        ] {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: arguments[0])
            process.arguments = Array(arguments.dropFirst())
            process.standardOutput = Pipe()
            process.standardError = Pipe()
            try? process.run()
            process.waitUntilExit()
        }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let global = home.appendingPathComponent("Library/Preferences/\(domain).plist")
        try? FileManager.default.removeItem(at: global)
        let byHost = home.appendingPathComponent("Library/Preferences/ByHost", isDirectory: true)
        if let names = try? FileManager.default.contentsOfDirectory(atPath: byHost.path) {
            for name in names where name.hasPrefix(domain) {
                try? FileManager.default.removeItem(at: byHost.appendingPathComponent(name))
            }
        }
    }
}

private struct TestFailure: Error, CustomStringConvertible, LocalizedError {
    var description: String
    init(_ description: String) { self.description = description }
    var errorDescription: String? { description }
}

private final class MemoryStore: PreferenceStore {
    var items: [Any] = []
    var thisMac = VisibilityFlags(statusItem: nil, controlCenterItem: nil)
    var everyMac = VisibilityFlags(statusItem: nil, controlCenterItem: nil)
    var live: Int?
    var restarts = 0

    func snapshot() throws -> HushSnapshot {
        HushSnapshot(
            macosVersion: "27.3",
            featureFlagEnabled: false,
            liveActivity: live,
            thisMac: thisMac,
            everyMac: everyMac,
            tracking: TrackedApplications.tracking(in: items),
            agentRunning: true
        )
    }

    func writeTrackedApplications(_ items: [Any]) throws -> TrackedWrite {
        self.items = items
        return TrackedWrite(backup: nil, usedAdministrator: false)
    }

    func readTrackedApplications() throws -> [Any] { items }

    func writeVisibility(_ flags: VisibilityFlags, currentHost: Bool) throws {
        if currentHost { thisMac = flags } else { everyMac = flags }
    }

    func deleteVisibility(currentHost: Bool) throws {
        let empty = VisibilityFlags(statusItem: nil, controlCenterItem: nil)
        if currentHost { thisMac = empty } else { everyMac = empty }
    }

    func setLiveActivity(_ value: Int) throws { live = value }
    func removeLiveActivity() throws { live = nil }
    func restartMenuBarAgent() throws { restarts += 1 }
}
