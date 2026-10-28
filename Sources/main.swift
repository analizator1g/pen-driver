// Pen Driver: a small user-space driver for the Wacom Intuos Pro M (PTH-651).
import AppKit
import ApplicationServices
import IOKit.hid
import SwiftUI

// MARK: - Logging

let logURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/PenDriver.log")
FileManager.default.createFile(atPath: logURL.path, contents: nil)
let logHandle = try? FileHandle(forWritingTo: logURL)
let logQueue = DispatchQueue(label: "PenDriver.log")

func log(_ message: String) {
    let line = "\(Date().formatted(.iso8601.time(includingFractionalSeconds: true))) \(message)\n"
    logQueue.async { logHandle?.write(line.data(using: .utf8)!) }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private var window: NSWindow?
    private let driver = PenDriver()
    private lazy var reader = HIDReader(driver: driver)

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(systemSymbolName: "pencil.tip", accessibilityDescription: "Pen Driver")
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ","))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Pen Driver", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu

        let trusted = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
        let hidAccess = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        log("launch: accessibility=\(trusted) inputMonitoring=\(hidAccess) \(Bundle.main.bundlePath)")
        checkPermissions()
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.checkPermissions() }
        reader.start()

        // Launched at login: stay in the menu bar. Launched by hand: show the window.
        let event = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !atLogin { showSettings() }
    }

    private func checkPermissions() {
        let live = LiveState.shared
        let canControl = AXIsProcessTrusted() || CGPreflightPostEventAccess()
        let canListen = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
        if canControl != live.canControl || canListen != live.canListen {
            log("permissions: ax=\(AXIsProcessTrusted()) postEvent=\(CGPreflightPostEventAccess()) listen=\(canListen)")
            live.canControl = canControl
            live.canListen = canListen
        }
    }

    // Opening the app again (e.g. from Finder) brings the window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    @objc func showSettings() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            w.title = "Pen Driver"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            window = w
        }
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    // Closing the window keeps the driver running in the menu bar.
    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
