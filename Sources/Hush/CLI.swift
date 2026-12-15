import Foundation

enum CLI {
    static func run(_ arguments: [String]) -> Int32? {
        let command = arguments.first
        switch command {
        case "--help", "-h", "help":
            print(help)
            return 0
        case "--version", "-v", "version":
            print("Hush \(AppVersion.short) (\(AppVersion.build))")
            return 0
        case "--self-test":
            return SelfTest.run()
        case "status":
            return status()
        case "hide":
            return perform { try HushEngine.hide(using: DefaultsPreferenceStore.live()) }
        case "restore", "show":
            return perform { try HushEngine.restore(using: DefaultsPreferenceStore.live()) }
        case nil:
            return nil
        default:
            fputs("Unknown command: \(command ?? "")\n\n\(help)\n", stderr)
            return 2
        }
    }

    private static func status() -> Int32 {
        do {
            let snapshot = try DefaultsPreferenceStore.live().snapshot()
            for line in HushEngine.statusLines(snapshot) {
                print(line)
            }
            return 0
        } catch {
            fputs("\(HushMessage.text(error))\n", stderr)
            return 1
        }
    }

    private static func perform(_ work: () throws -> HushResult) -> Int32 {
        do {
            let result = try work()
            print(result.summary)
            return 0
        } catch {
            fputs("\(HushMessage.text(error))\n", stderr)
            return 1
        }
    }

    private static let help = """
    Hush hides the macOS 27.3 System & App Protection Override menu bar badge.

    Usage:
      Hush                 Open the window
      Hush status          Show whether the badge is hidden
      Hush hide            Keep the badge off the menu bar
      Hush restore         Let the badge appear again
      Hush --self-test
      Hush --help
      Hush --version

    Hush does not remove app permissions, and it does not turn off System Integrity Protection.
    """
}

enum AppVersion {
    static let short = "1.0.4"
    static let build = "5"
}
