import AppKit
import SwiftUI

@main
struct MainEntry {
    static func main() {
        if let code = CLI.run(Array(CommandLine.arguments.dropFirst())) {
            exit(code)
        }

        let app = NSApplication.shared
        let delegate = AppDelegate.shared
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        NSWindow.allowsAutomaticWindowTabbing = false
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    static let shared = AppDelegate()

    private var window: NSWindow?
    private let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        clearSavedWindowFrames()
        buildMainMenu()
        model.reload()

        let contentSize = NSSize(width: 440, height: 400)
        let hosting = NSHostingView(rootView: ContentView(model: model))
        hosting.frame = NSRect(origin: .zero, size: contentSize)
        hosting.sizingOptions = []
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = Theme.windowNS.cgColor

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Hush"
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = Theme.windowNS
        window.contentView = hosting
        window.setContentSize(contentSize)
        window.contentMinSize = contentSize
        window.contentMaxSize = contentSize
        window.isRestorable = false
        // A previous build saved a multi-thousand-point height. Do not restore it.
        window.setFrameAutosaveName("")
        placeOnScreen(window)
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
    }

    /// Earlier builds let SwiftUI stretch the window, then saved that frame.
    private func clearSavedWindowFrames() {
        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("NSWindow Frame Hush") {
            defaults.removeObject(forKey: key)
        }
    }

    private func placeOnScreen(_ window: NSWindow) {
        guard let visible = (window.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else {
            window.center()
            return
        }
        var frame = window.frame
        frame.size.width = min(frame.width, visible.width - 24)
        frame.size.height = min(frame.height, visible.height - 24)
        frame.origin.x = visible.midX - frame.width / 2
        frame.origin.y = visible.midY - frame.height / 2
        window.setFrame(frame, display: false)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    @objc private func hideBadge(_ sender: Any?) { model.hideBadge() }
    @objc private func showBadge(_ sender: Any?) { model.showBadge() }
    @objc private func refresh(_ sender: Any?) { model.reload() }

    @objc private func showAbout(_ sender: Any?) {
        let credits = NSAttributedString(
            string: """
            Hush hides the macOS 27.3 menu bar badge for \
            System & App Protection Override.

            Apps keep the access you already gave them. \
            Hush does not turn off System Integrity Protection.
            """,
            attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                .foregroundColor: NSColor.labelColor,
            ]
        )
        NSApp.orderFrontStandardAboutPanel(
            options: [
                .applicationName: "Hush",
                .applicationVersion: AppVersion.short,
                .version: AppVersion.build,
                .credits: credits,
            ]
        )
    }

    private func buildMainMenu() {
        let main = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Hush", action: #selector(showAbout(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Hush", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
            .keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Hush", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let appItem = NSMenuItem()
        appItem.submenu = appMenu
        appMenu.items.forEach { $0.target = $0.action == #selector(showAbout(_:)) ? self : nil }
        main.addItem(appItem)

        let badgeMenu = NSMenu(title: "Badge")
        let hide = badgeMenu.addItem(withTitle: "Hide the Badge", action: #selector(hideBadge(_:)), keyEquivalent: "B")
        hide.keyEquivalentModifierMask = [.command, .shift]
        hide.target = self
        let show = badgeMenu.addItem(withTitle: "Show the Badge", action: #selector(showBadge(_:)), keyEquivalent: "R")
        show.keyEquivalentModifierMask = [.command, .shift]
        show.target = self
        let refreshItem = badgeMenu.addItem(withTitle: "Refresh", action: #selector(refresh(_:)), keyEquivalent: "r")
        refreshItem.target = self
        let badgeItem = NSMenuItem()
        badgeItem.submenu = badgeMenu
        main.addItem(badgeItem)

        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.miniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.zoom(_:)), keyEquivalent: "")
        let windowItem = NSMenuItem()
        windowItem.submenu = windowMenu
        main.addItem(windowItem)

        NSApp.mainMenu = main
        NSApp.windowsMenu = windowMenu
    }
}
