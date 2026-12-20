import AppKit
import CoreGraphics

enum Actions {
    /// Runs an action. Returns false if it could not be understood.
    @discardableResult
    static func perform(_ action: Action) -> Bool {
        if action.block == true { return true }
        if let combo = action.keystroke { return sendKeystroke(combo) }
        if let app = action.open { return openApp(app) }
        return false
    }

    // MARK: Keystrokes

    /// Sends a combo such as "cmd+shift+]" or "ctrl+up".
    static func sendKeystroke(_ combo: String) -> Bool {
        guard let (keyCode, flags) = parse(combo) else {
            NSLog("MouseRemap: can't understand keystroke '\(combo)'")
            return false
        }
        // A private event source keeps the physical modifier state out of the combo.
        let source = CGEventSource(stateID: .privateState)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        else { return false }
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }

    static func parse(_ combo: String) -> (CGKeyCode, CGEventFlags)? {
        // "+" separates parts; for the plus key itself use "=" (e.g. "cmd+=" to zoom in).
        let parts = combo.lowercased().split(separator: "+", omittingEmptySubsequences: false).map(String.init)
        guard let keyName = parts.last, let code = keyCodes[keyName.trimmingCharacters(in: .whitespaces)]
        else { return nil }

        var flags: CGEventFlags = []
        for mod in parts.dropLast() {
            switch mod.trimmingCharacters(in: .whitespaces) {
            case "cmd", "command": flags.insert(.maskCommand)
            case "shift": flags.insert(.maskShift)
            case "ctrl", "control": flags.insert(.maskControl)
            case "alt", "opt", "option": flags.insert(.maskAlternate)
            case "fn": flags.insert(.maskSecondaryFn)
            default: return nil
            }
        }
        // Arrow/function keys normally carry the fn/numpad flags; mirror that.
        if [123, 124, 125, 126].contains(code) { flags.insert(.maskNumericPad); flags.insert(.maskSecondaryFn) }
        return (code, flags)
    }

    /// US-ANSI virtual key codes (physical key positions).
    static let keyCodes: [String: CGKeyCode] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
        "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
        "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26,
        "-": 27, "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35,
        "return": 36, "enter": 36, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42,
        ",": 43, "/": 44, "n": 45, "m": 46, ".": 47, "tab": 48, "space": 49, "`": 50,
        "delete": 51, "backspace": 51, "escape": 53, "esc": 53,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100,
        "f9": 101, "f10": 109, "f11": 103, "f12": 111,
        "home": 115, "pageup": 116, "forwarddelete": 117, "end": 119, "pagedown": 121,
        "left": 123, "right": 124, "down": 125, "up": 126,
    ]

    // MARK: Apps

    /// Opens an app given a name ("Mission Control"), a path, or a bundle id.
    static func openApp(_ target: String) -> Bool {
        let ws = NSWorkspace.shared
        var url: URL?
        if target.hasPrefix("/") {
            url = URL(fileURLWithPath: target)
        } else if let byID = ws.urlForApplication(withBundleIdentifier: target) {
            url = byID
        } else {
            for dir in ["/System/Applications", "/Applications", "/System/Applications/Utilities",
                        "/Applications/Utilities"] {
                let candidate = URL(fileURLWithPath: "\(dir)/\(target).app")
                if FileManager.default.fileExists(atPath: candidate.path) { url = candidate; break }
            }
        }
        guard let appURL = url else {
            NSLog("MouseRemap: can't find app '\(target)'")
            return false
        }
        ws.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration())
        return true
    }
}
