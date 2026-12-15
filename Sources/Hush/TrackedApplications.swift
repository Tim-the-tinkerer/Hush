import Foundation

/// Control Center stores each menu-bar app as a pair:
/// identity dictionary, then a settings dictionary.
/// Hush only inserts or removes the transparency-indicator pair.
enum TrackedApplications {
    static let agentBundleID = "com.apple.accessibility.AXVisualSupportAgent"

    enum Tracking: Equatable {
        case absent
        case allowed
        case blocked
    }

    enum EditError: Error, Equatable, CustomStringConvertible, LocalizedError {
        case oddCount(Int)
        case notADictionary(index: Int)
        case otherAppsChanged

        var errorDescription: String? { description }

        var description: String {
            switch self {
            case .oddCount(let count):
                return "Control Center’s menu bar list has \(count) entries, which is not a list of pairs. Hush left it alone."
            case .notADictionary(let index):
                return "Control Center’s menu bar list has an entry Hush does not understand at index \(index). Hush left it alone."
            case .otherAppsChanged:
                return "Hiding the badge would have changed another app’s menu bar entry. Hush left the list alone."
            }
        }
    }

    static func bundleID(_ value: Any) -> String? {
        guard let dict = PlistValue.dictionary(value),
              let bundle = PlistValue.dictionary(dict["bundle"] ?? NSNull()),
              let identifier = bundle["_0"] as? String
        else { return nil }
        return identifier
    }

    static func tracking(in items: [Any]) -> Tracking {
        guard let allowed = isAllowed(in: items) else { return .absent }
        return allowed ? .allowed : .blocked
    }

    static func hiding(_ items: [Any]) throws -> [Any] {
        let kept = try removingAgent(items)
        let next = [identityEntry(), settingsEntry(allowed: false)] + kept
        try assertOtherAppsUnchanged(before: items, after: next)
        return next
    }

    static func restoring(_ items: [Any]) throws -> [Any] {
        let next = try removingAgent(items)
        try assertOtherAppsUnchanged(before: items, after: next)
        return next
    }

    static func orderedBundleIDs(_ items: [Any]) throws -> [String?] {
        try pairs(items).map { bundleID($0.identity) }
    }

    private static func isAllowed(in items: [Any]) -> Bool? {
        guard let pair = try? pairs(items).first(where: { bundleID($0.identity) == agentBundleID }) else {
            return nil
        }
        return PlistValue.boolean(pair.settings["isAllowed"] ?? NSNull())
    }

    private static func removingAgent(_ items: [Any]) throws -> [Any] {
        try pairs(items)
            .filter { bundleID($0.identity) != agentBundleID }
            .flatMap { [$0.identity, $0.settings] }
    }

    private static func pairs(_ items: [Any]) throws -> [(identity: Any, settings: [String: Any])] {
        guard items.count.isMultiple(of: 2) else { throw EditError.oddCount(items.count) }
        var result: [(identity: Any, settings: [String: Any])] = []
        result.reserveCapacity(items.count / 2)
        var index = 0
        while index < items.count {
            guard PlistValue.dictionary(items[index]) != nil else {
                throw EditError.notADictionary(index: index)
            }
            guard let settings = PlistValue.dictionary(items[index + 1]) else {
                throw EditError.notADictionary(index: index + 1)
            }
            result.append((items[index], settings))
            index += 2
        }
        return result
    }

    private static func assertOtherAppsUnchanged(before: [Any], after: [Any]) throws {
        let beforeIDs = try orderedBundleIDs(before).filter { $0 != agentBundleID }
        let afterIDs = try orderedBundleIDs(after).filter { $0 != agentBundleID }
        guard beforeIDs == afterIDs else { throw EditError.otherAppsChanged }
    }

    private static func identityEntry() -> [String: Any] {
        ["bundle": ["_0": agentBundleID]]
    }

    private static func settingsEntry(allowed: Bool) -> [String: Any] {
        [
            "isAllowed": allowed,
            "location": identityEntry(),
            "menuItemLocations": [identityEntry()],
        ]
    }
}
