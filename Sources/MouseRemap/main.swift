import AppKit
import ApplicationServices
import ServiceManagement

/// Menu-bar app: no Dock icon, no network, no background helpers.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let tap = EventTap()
    private let hidpp = LogitechHIDPP()
    private let gestureStatusItem = NSMenuItem(title: "Gesture button: starting…", action: nil, keyEquivalent: "")
    private var statusItem: NSStatusItem!
    private let enabledItem = NSMenuItem(title: "Enabled", action: #selector(toggleEnabled), keyEquivalent: "")
    private let lastButtonItem = NSMenuItem(title: "Last button: –", action: nil, keyEquivalent: "")
    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
    private var tapStarted = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(systemSymbolName: "computermouse", accessibilityDescription: "MouseRemap")

        let menu = NSMenu()
        menu.addItem(statusLine)
        menu.addItem(gestureStatusItem)
        menu.addItem(lastButtonItem)
        menu.addItem(.separator())
        menu.addItem(enabledItem)
        menu.addItem(withTitle: "Reload Config", action: #selector(reloadConfig), keyEquivalent: "r")
        menu.addItem(withTitle: "Edit Config…", action: #selector(openConfig), keyEquivalent: "e")
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Open Accessibility Settings…", action: #selector(openAccessibility), keyEquivalent: "")
        menu.addItem(withTitle: "Open Input Monitoring Settings…", action: #selector(openInputMonitoring), keyEquivalent: "")
        menu.addItem(withTitle: "Show App in Finder", action: #selector(revealApp), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit MouseRemap", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for item in menu.items where item.action != nil && item.target == nil
            && item.action != #selector(NSApplication.terminate(_:)) {
            item.target = self
        }
        statusItem.menu = menu

        tap.onButton = { [weak self] name in self?.lastButtonItem.title = "Last button: \(name)" }
        hidpp.onStatus = { [weak self] text in self?.gestureStatusItem.title = text }
        hidpp.onGesture = { [weak self] name in self?.handleGesture(name) }

        reloadConfig()
        startTapWhenTrusted()
        hidpp.start()

        // The mouse can forget the diversion while the Mac sleeps; set it again on wake.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self?.hidpp.reapply() }
        }
        refreshMenu()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hidpp.stop()
    }

    private func handleGesture(_ name: String) {
        lastButtonItem.title = "Last button: \(name)"
        guard tap.enabled else { return }
        let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        if let action = tap.config.action(button: name, bundleID: bundleID) {
            Actions.perform(action)
        }
    }

    /// The event tap needs Accessibility permission. Ask once, then retry until granted.
    private func startTapWhenTrusted() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        if AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary), tap.start() {
            tapStarted = true
            refreshMenu()
            return
        }
        statusLine.title = "Waiting for Accessibility permission…"
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            if AXIsProcessTrusted(), self.tap.start() {
                timer.invalidate()
                self.tapStarted = true
                self.refreshMenu()
            }
        }
    }

    private func refreshMenu() {
        enabledItem.state = tap.enabled ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        if tapStarted {
            statusLine.title = tap.enabled ? "Active" : "Paused"
        }
        statusItem.button?.appearsDisabled = !(tapStarted && tap.enabled)
    }

    @objc private func toggleEnabled() {
        tap.enabled.toggle()
        refreshMenu()
    }

    @objc private func reloadConfig() {
        do {
            tap.config = try Config.load()
            hidpp.swipeThreshold = max(10, tap.config.gestureThreshold)
            if tapStarted { statusLine.title = "Active" }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Config error"
            alert.informativeText = "\(Config.fileURL.path)\n\n\(error)"
            alert.runModal()
        }
    }

    @objc private func openConfig() {
        _ = try? Config.load() // make sure the file exists
        NSWorkspace.shared.open(Config.fileURL)
    }

    @objc private func openAccessibility() {
        openSettings("Privacy_Accessibility")
    }

    @objc private func openInputMonitoring() {
        openSettings("Privacy_ListenEvent")
    }

    private func openSettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Opens Finder with the app selected, so it can be dragged into a permission list.
    @objc private func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSLog("MouseRemap: login item change failed: \(error)")
        }
        refreshMenu()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
