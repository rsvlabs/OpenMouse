import Foundation

/// What a mouse button should do. Exactly one field is expected to be set.
///   { "keystroke": "cmd+[" }        – send a key combo
///   { "open": "Mission Control" }   – open an app (name, path or bundle id)
///   { "block": true }               – swallow the click, do nothing
/// A button that is not listed keeps its normal behaviour.
struct Action: Codable, Equatable {
    var keystroke: String?
    var open: String?
    var block: Bool?
}

/// Button names used as keys in the config file.
/// The gesture button (MX Master) uses "gesture" for a click, and
/// "gestureUp/Down/Left/Right" for hold-and-swipe; see LogitechHIDPP.swift.
/// Raw CGEvent button numbers: 0 left, 1 right, 2 middle, 3 back, 4 forward, 5+ extra.
/// Left and right are never remapped (so you can't lock yourself out).
enum ButtonName {
    static func name(for number: Int64) -> String {
        switch number {
        case 2: return "middle"
        case 3: return "back"
        case 4: return "forward"
        default: return "button\(number)"
        }
    }
}

struct Config: Codable {
    var reverseVerticalScroll: Bool = false
    var reverseHorizontalScroll: Bool = false
    /// Raw mouse counts to move while holding the gesture button before it counts as a swipe.
    var gestureThreshold: Int = 60
    /// Button name → action, applied in every app.
    var buttons: [String: Action] = [:]
    /// Bundle id → (button name → action). Overrides `buttons` for that app.
    var appOverrides: [String: [String: Action]] = [:]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        reverseVerticalScroll = try c.decodeIfPresent(Bool.self, forKey: .reverseVerticalScroll) ?? false
        reverseHorizontalScroll = try c.decodeIfPresent(Bool.self, forKey: .reverseHorizontalScroll) ?? false
        gestureThreshold = try c.decodeIfPresent(Int.self, forKey: .gestureThreshold) ?? 60
        buttons = try c.decodeIfPresent([String: Action].self, forKey: .buttons) ?? [:]
        appOverrides = try c.decodeIfPresent([String: [String: Action]].self, forKey: .appOverrides) ?? [:]
    }

    func action(button: String, bundleID: String?) -> Action? {
        if let id = bundleID, let override = appOverrides[id]?[button] { return override }
        return buttons[button]
    }

    static let defaultJSON = """
    {
      "reverseVerticalScroll": false,
      "reverseHorizontalScroll": false,
      "gestureThreshold": 60,

      "buttons": {
        "back":    { "keystroke": "cmd+[" },
        "forward": { "keystroke": "cmd+]" },

        "gesture":      { "keystroke": "ctrl+up" },
        "gestureUp":    { "keystroke": "ctrl+up" },
        "gestureDown":  { "keystroke": "ctrl+down" },
        "gestureLeft":  { "keystroke": "ctrl+right" },
        "gestureRight": { "keystroke": "ctrl+left" }
      },

      "appOverrides": {
        "com.microsoft.VSCode": {
          "back":    { "keystroke": "ctrl+-" },
          "forward": { "keystroke": "ctrl+shift+-" }
        }
      }
    }

    """

    static var fileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/openmouse/config.json")
    }

    /// Loads the config, writing the default one on first run.
    static func load() throws -> Config {
        let url = fileURL
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            // Carry over a config from the project's earlier name, MouseRemap.
            let legacy = fm.homeDirectoryForCurrentUser.appendingPathComponent(".config/mouseremap/config.json")
            if fm.fileExists(atPath: legacy.path) {
                try fm.copyItem(at: legacy, to: url)
            } else {
                try defaultJSON.write(to: url, atomically: true, encoding: .utf8)
            }
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(Config.self, from: data)
    }
}
