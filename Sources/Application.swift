import AppKit
import SwiftUI

@main
struct DriveCheck {
    @MainActor static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        if let option = args.first, !option.hasPrefix("-psn_") {
            do {
                if option == "--preview" || option == "--ui-check" {
                    let app = NSApplication.shared
                    app.setActivationPolicy(.prohibited)
                    try Preview.run(args)
                } else {
                    try Command.run(args)
                }
            } catch {
                let problem = error as? Problem ?? .malformed
                FileHandle.standardError.write(Data((problem.message + "\n").utf8))
                exit(1)
            }
            return
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

final class CheckWindow: NSWindow {
    // Accessory windows don't have a visible Edit menu.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command, let key = event.charactersIgnoringModifiers {
            let actions = ["a": "selectAll:", "c": "copy:", "x": "cut:", "v": "paste:", "z": "undo:"]
            if let action = actions[key], NSApp.sendAction(Selector(action), to: nil, from: self) { return true }
            if key == "w" {
                performClose(nil)
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let session = Session()
    private var status: NSStatusItem?
    private var window: NSWindow?
    func applicationDidFinishLaunching(_ notification: Notification) {
        makeMenu()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let b = status?.button {
            b.image = NSImage(
                systemSymbolName: "externaldrive.badge.icloud", accessibilityDescription: "DriveCheck")
            if b.image == nil {
                b.image = NSImage(systemSymbolName: "externaldrive", accessibilityDescription: "DriveCheck")
            }
            b.toolTip = "DriveCheck"
            b.target = self
            b.action = #selector(toggle)
        }
        show()
    }
    private func makeMenu() {
        let bar = NSMenu()
        for (title, commands) in [
            ("DriveCheck", [("Quit DriveCheck", "terminate:", "q")]),
            (
                "Edit",
                [
                    ("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"),
                    ("Select All", "selectAll:", "a"),
                ]
            ),
        ] {
            let sub = NSMenu(title: title)
            let menu = bar.addItem(withTitle: title, action: nil, keyEquivalent: "")
            menu.submenu = sub
            for (label, selector, key) in commands {
                sub.addItem(withTitle: label, action: Selector(selector), keyEquivalent: key)
            }
        }
        NSApp.mainMenu = bar
    }
    func show() {
        if window == nil {
            let w = CheckWindow(
                contentRect: .init(x: 0, y: 0, width: 656, height: 574),
                styleMask: [.titled, .closable, .resizable, .miniaturizable],
                backing: .buffered, defer: false)
            w.title = "DriveCheck"
            w.contentView = NSHostingView(rootView: DriveView(s: session))
            w.setContentSize(.init(width: 656, height: 574))
            w.contentMinSize = .init(width: 592, height: 460)
            w.isReleasedWhenClosed = false
            w.isRestorable = false
            w.delegate = self
            w.center()
            window = w
        }
        if session.mode == .accounts && !session.isBusy { session.accounts() }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
    @objc private func toggle() {
        if window?.attachedSheet != nil {
            show()
            return
        }
        if window?.isKeyWindow == true { window?.performClose(nil) } else { show() }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }
    func windowWillClose(_ notification: Notification) { session.forget() }
    func applicationWillTerminate(_ notification: Notification) {
        session.stop()
        if let status { NSStatusBar.system.removeStatusItem(status) }
    }
}
