# OpenMouse

**A tiny, open-source replacement for Logi Options+ on macOS.**
Remap your mouse's extra buttons, including the MX Master's gesture button, with a single
readable config file. No account, no cloud, no telemetry, no background daemons.

<p align="center">
  <img src="docs/menu.png" width="380" alt="The OpenMouse menu-bar menu, showing status, Enabled, Reload Config, Edit Config, Launch at Login and the permission shortcuts">
</p>

- ~700 lines of Swift, no dependencies. You can read the whole thing in an afternoon.
- **No network code at all.** The binary doesn't link any networking API (see [Verify it yourself](#verify-it-yourself)).
- A single ~150 KB menu-bar app. No kernel extension, no helper tools, no auto-updater.
- Built and signed on your own Mac from source.

> OpenMouse is an independent project. It is not affiliated with or endorsed by Logitech.
> "Logitech", "Logi", "MX Master" and "Options+" are trademarks of Logitech.

---

## Contents

- [Why](#why)
- [Features](#features)
- [Supported devices](#supported-devices)
- [Requirements](#requirements)
- [Install](#install)
- [Permissions](#permissions)
- [Using the menu](#using-the-menu)
- [Configuration](#configuration)
- [Recipes](#recipes)
- [How it works](#how-it-works)
- [Privacy and security](#privacy-and-security)
- [Troubleshooting](#troubleshooting)
- [Uninstall](#uninstall)
- [Removing Logi Options+](#removing-logi-options)
- [Limitations and roadmap](#limitations-and-roadmap)
- [Contributing](#contributing)
- [License](#license)

---

## Why

Vendor mouse software tends to be large and closed. It wants an account, a long list of
system permissions, background services and network access, just to turn a button press
into a keyboard shortcut. OpenMouse does only that job, with the smallest set of
permissions macOS allows, in code you can audit.

## Features

- **Remap extra buttons**: middle (wheel click), back, forward, and any further buttons
  (`button5`, `button6`, …).
- **MX Master gesture button**: click, plus hold-and-swipe up / down / left / right,
  each with its own action.
- **Actions**: send any key combination, open any app, or disable a button.
- **Per-app overrides**: different mappings in, for example, VS Code or Chrome.
- **Mouse-only scroll direction**: reverse the mouse wheel and/or thumb wheel without
  affecting the trackpad's "natural scrolling".
- **Menu-bar controls**: enable/pause, reload config, edit config, launch at login, and a
  **Last button** display that shows the name of each button you press.

Left and right click are **never** touched, so a bad config can't lock you out.

## Supported devices

| Device | Extra buttons | Gesture button |
|---|---|---|
| Logitech MX Master 3S (Bluetooth) | ✅ | ✅ (primary target) |
| Other Logitech HID++ 2.0 mice with a gesture button (MX Master 3, …), over Bluetooth | ✅ | ✅ expected |
| Logitech mice through a Bolt / Unifying USB receiver | ✅ | ❌ not yet |
| Any other mouse with back/forward/middle buttons | ✅ | – |

Features stored on the mouse itself keep working without any software: DPI,
SmartShift (ratchet/free-spin wheel mode), the wheel-mode button and the thumb wheel's
horizontal scrolling.

## Requirements

- macOS 13 Ventura or newer (developed on macOS 27)
- Swift 5.9+ toolchain: either Xcode or just the Command Line Tools:

```bash
xcode-select --install
```

## Install

There's no prebuilt download. You build it yourself, which takes about 20 seconds, so you
know exactly what you're running.

```bash
git clone https://github.com/rsvlabs/OpenMouse.git
```

```bash
cd OpenMouse && ./build.sh install
```

```bash
open ~/Applications/OpenMouse.app
```

`./build.sh` alone builds `build/OpenMouse.app` without installing it.

If Logi Options+ is still installed, **quit it first** (or [remove it](#removing-logi-options)).
Both apps would otherwise fight over the gesture button.

## Permissions

On first launch, grant OpenMouse these two permissions in
**System Settings → Privacy & Security**. The menu has shortcuts to both panes, and
**Show App in Finder** lets you drag the app into a list if it isn't there.

| Permission | Why it's needed | Needed for |
|---|---|---|
| **Accessibility** (shown on newer macOS as **System & App Protection Override**) | To see extra mouse-button and scroll events, and to send the key combos you configure | Everything |
| **Input Monitoring** | To open the mouse's HID++ channel and ask it to report the gesture button | Gesture button only. Deny it if you don't need it. |

OpenMouse picks up the permissions within a few seconds; no restart is needed. If the
gesture line in the menu still asks for Input Monitoring after you've allowed it, quit and
reopen the app once.

macOS doesn't always show a permission prompt for locally signed apps. If OpenMouse isn't
listed, add it with the **+** button below the list (`~/Applications/OpenMouse.app`).

> **After every rebuild** macOS treats the app as new, because locally signed apps are
> identified by their exact binary. Remove the old entries and grant them again, or reset
> them with:
>
> ```bash
> tccutil reset Accessibility local.openmouse; tccutil reset ListenEvent local.openmouse
> ```

## Using the menu

Click the mouse icon in the menu bar:

| Item | What it does |
|---|---|
| **Active / Paused / Waiting for …** | Overall status |
| **Gesture button: …** | `ready (device name)`, `allow Input Monitoring`, or `no Logitech mouse connected` |
| **Last button: …** | Name of the last extra button pressed. Use it to find names for your config. |
| **Enabled** | Pause or resume all remapping |
| **Reload Config** (⌘R) | Re-read the config file after editing it |
| **Edit Config…** (⌘E) | Open the config file in your default editor |
| **Launch at Login** | Start OpenMouse automatically |
| **Open Accessibility / Input Monitoring Settings…** | Jump to the right Settings pane |
| **Show App in Finder** | Reveal the app, to drag it into a permission list |

## Configuration

The config lives at **`~/.config/openmouse/config.json`** and is created with defaults on
first launch. Edit it, save, then choose **Reload Config**. A mistake (for example a missing
comma) shows an error that says what's wrong, and the previous config stays in effect.

A fuller example is in [`examples/config.example.json`](examples/config.example.json).

```json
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
```

### Settings

| Key | Type | Default | Meaning |
|---|---|---|---|
| `buttons` | object | see above | Button name → action, used in every app |
| `appOverrides` | object | `{}` | App bundle ID → (button name → action). Wins over `buttons` in that app. |
| `reverseVerticalScroll` | bool | `false` | Flip the mouse wheel. Trackpads and Magic Mouse are not affected. |
| `reverseHorizontalScroll` | bool | `false` | Flip horizontal scrolling (the MX Master thumb wheel) |
| `gestureThreshold` | number | `60` | How far to move (raw mouse units) while holding the gesture button before it counts as a swipe. Raise it if clicks turn into swipes by accident. |

### Button names

| Name | MX Master 3S button |
|---|---|
| `middle` | Wheel click |
| `back` | Lower thumb button |
| `forward` | Upper thumb button |
| `button5`, `button6`, … | Extra buttons on other mice |
| `gesture` | Gesture button (under the thumb), clicked |
| `gestureUp` / `gestureDown` / `gestureLeft` / `gestureRight` | Gesture button held while moving the mouse |

Not sure what a button is called? Press it and read **Last button** in the menu.
Buttons you leave out keep their normal behaviour.

### Actions

Each button maps to one action:

| Action | Example | Notes |
|---|---|---|
| Key combination | `{ "keystroke": "cmd+shift+t" }` | Modifiers joined with `+`, key last |
| Open an app | `{ "open": "Mission Control" }` | App name, bundle ID (`com.apple.Safari`) or full path |
| Disable | `{ "block": true }` | The click is swallowed |

**Modifiers:** `cmd` (`command`), `shift`, `ctrl` (`control`), `alt` (`opt`, `option`), `fn`

**Keys:**
- Letters `a`–`z` and digits `0`–`9`
- Punctuation `-` `=` `[` `]` `;` `'` `,` `.` `/` `\` `` ` ``. For **+**, use `=` with `shift`, or just `=`, which most apps accept for zoom in.
- `space`, `tab`, `return` (`enter`), `esc` (`escape`), `delete` (`backspace`), `forwarddelete`
- `up`, `down`, `left`, `right`, `home`, `end`, `pageup`, `pagedown`
- `f1`–`f12`

Keys are by **physical position on a US keyboard**. On other layouts, pick the key that sits
in the same place.

### Per-app overrides

Find an app's bundle ID:

```bash
osascript -e 'id of app "Visual Studio Code"'
```

Then add it under `appOverrides`. Only the buttons you list change; the others fall back
to `buttons`.

## Recipes

| Goal | Config |
|---|---|
| **Slide the whole screen to the previous/next desktop (Space)** | `"back": { "keystroke": "ctrl+left" }, "forward": { "keystroke": "ctrl+right" }` |
| Mission Control | `{ "keystroke": "ctrl+up" }` or `{ "open": "Mission Control" }` |
| App Exposé (windows of current app) | `{ "keystroke": "ctrl+down" }` |
| Show Desktop | `{ "keystroke": "fn+f11" }` |
| Previous / next browser tab | `{ "keystroke": "cmd+shift+[" }` / `{ "keystroke": "cmd+shift+]" }` |
| Reopen closed tab | `{ "keystroke": "cmd+shift+t" }` |
| Close tab / window | `{ "keystroke": "cmd+w" }` |
| Copy / paste | `{ "keystroke": "cmd+c" }` / `{ "keystroke": "cmd+v" }` |
| Screenshot of an area | `{ "keystroke": "cmd+shift+4" }` |
| Launchpad / Apps | `{ "open": "Launchpad" }` (or `"Apps"` on newer macOS) |
| Undo / redo | `{ "keystroke": "cmd+z" }` / `{ "keystroke": "cmd+shift+z" }` |

Desktop switching (`ctrl+left` / `ctrl+right`) and Mission Control (`ctrl+up` / `ctrl+down`)
use the macOS shortcuts in **System Settings → Keyboard → Keyboard Shortcuts → Mission
Control**. They're on by default. You need at least two desktops to switch between: open
Mission Control and click **+** at the top.

## How it works

```
Sources/OpenMouse/
├── main.swift            Menu-bar app, permissions, wiring
├── EventTap.swift        Intercepts extra-button and scroll events (CGEventTap)
├── LogitechHIDPP.swift   Talks HID++ 2.0 to Logitech mice for the gesture button
├── Actions.swift         Sends key combos, opens apps
└── Config.swift          Config file format, defaults and loading
build.sh                  Builds the .app bundle and signs it locally (ad-hoc)
```

**Ordinary buttons.** `EventTap.swift` installs a macOS event tap that sees only
"other mouse button" and scroll-wheel events. When a configured button is pressed, the
original click is swallowed and the action runs instead. Unconfigured buttons pass
through unchanged.

**Gesture button.** On MX Master mice this button doesn't send a normal click; it only
reports through Logitech's HID++ protocol. `LogitechHIDPP.swift`:

1. Finds Logitech devices exposing the HID++ channel (vendor `0x046D`, usage page `0xFF43`).
2. Asks which feature slot holds *Reprogrammable Controls* (feature `0x1B04`).
3. Asks the mouse to **divert** control `0x00C3` (the gesture button), plus raw movement
   while it's held, to software.
4. Turns the reported presses and movement into `gesture` or `gestureUp/Down/Left/Right`.

Diversion is **not stored on the mouse**. It is undone when OpenMouse quits, when the mouse
reconnects or powers off, or when it's paired with another computer. OpenMouse reapplies it
automatically on reconnect and after the Mac wakes. Other Logitech HID++ devices (for
example a Logitech keyboard) are probed too; they simply reject the request and are ignored.

Protocol details come from the public documentation of the
[Solaar](https://github.com/pwr-Solaar/Solaar) and
[libratbag](https://github.com/libratbag/libratbag) projects.

## Privacy and security

What OpenMouse **does**:
- Reads extra-button presses (not left/right click) and scroll events.
- Sends the key combinations and opens the apps that **you** put in your config.
- Sends the HID++ requests described above to Logitech devices.
- Reads `~/.config/openmouse/config.json`, and creates it if it's missing.

What it **doesn't** do:
- No network access, no analytics, no update checks.
- It never sees keyboard input. The event tap doesn't subscribe to key events.
- It doesn't write to the mouse's permanent memory.
- It has no background daemons, launch agents or privileged helpers. "Launch at Login" uses
  the standard macOS login-item API and can be turned off from the menu or System Settings.

### Verify it yourself

Check that the binary doesn't link networking APIs (no output means none):

```bash
nm -u build/OpenMouse.app/Contents/MacOS/OpenMouse | grep -i -E 'URLSession|socket|CFNetwork|nw_'
```

Check the signature (ad-hoc, made on your machine):

```bash
codesign -dv build/OpenMouse.app
```

## Troubleshooting

| Problem | Fix |
|---|---|
| Menu says **Waiting for Accessibility permission…** | Allow OpenMouse under Privacy & Security → Accessibility (or "System & App Protection Override"). Add it with **+** if it isn't listed. |
| **Gesture button: allow Input Monitoring** | Allow it under Privacy & Security → Input Monitoring, then quit and reopen OpenMouse. |
| **Gesture button: no Logitech mouse connected** | Wake the mouse (move it) and make sure it's connected over Bluetooth, not a USB receiver. |
| It stopped working after rebuilding | Permissions are tied to the exact binary. Re-grant them (see [Permissions](#permissions)). |
| Gesture button does nothing / acts strangely | Quit Logi Options+ (and its helper processes). Only one app can divert the button. |
| Clicks on the gesture button register as swipes | Raise `gestureThreshold`, for example to `100`. |
| Desktop switching doesn't work | Make sure you have 2+ desktops and the Mission Control shortcuts are enabled in Keyboard Shortcuts. |
| A shortcut types the wrong character | Keys are US-layout positions. Pick the key in the same physical place. |
| Config changes have no effect | Choose **Reload Config**. If an error shows, fix the JSON it points to. |

Live log of what the app is doing:

```bash
log stream --predicate 'eventMessage CONTAINS "OpenMouse"'
```

## Uninstall

1. Choose **Quit OpenMouse** from the menu (turn off **Launch at Login** first if you enabled it).
2. Remove its permissions **while the app still exists**. `tccutil` finds the app by its
   bundle ID, so it fails with error -10814 once the app is deleted:

```bash
tccutil reset Accessibility local.openmouse; tccutil reset ListenEvent local.openmouse
```

3. Delete the app and its config:

```bash
rm -rf ~/Applications/OpenMouse.app ~/.config/openmouse
```

If you already deleted the app, remove its entries by hand instead: in **System Settings →
Privacy & Security → Accessibility** and **→ Input Monitoring**, select it and click **−**.
Also check **General → Login Items & Extensions**.

## Removing Logi Options+

1. Run Logitech's uninstaller (in `/Applications` or `/Applications/Utilities`).
2. Look for leftovers:

```bash
ls /Library/LaunchAgents /Library/LaunchDaemons ~/Library/LaunchAgents 2>/dev/null | grep -i logi
```

and the folder `~/Library/Application Support/LogiOptionsPlus`.

3. In System Settings → Privacy & Security, remove Logi entries from Accessibility,
   Input Monitoring and Bluetooth. Then check **General → Login Items & Extensions**.

## Limitations and roadmap

- Gesture button works over **Bluetooth only**. Bolt/Unifying receivers use a different
  device index and aren't supported yet.
- No settings window yet; configuration is the JSON file.
- No DPI or SmartShift controls. These are stored on the mouse and already work without software.
- Key combos use US-layout key positions.
- Locally signed builds must be re-granted permissions after each rebuild.

Ideas and pull requests for any of these are welcome.

## Contributing

1. Fork and clone the repo.
2. Make your change in `Sources/OpenMouse/`. Keep it small, readable and dependency-free.
3. Build and try it:

```bash
./build.sh install && open ~/Applications/OpenMouse.app
```

4. Open a pull request describing what you changed and which mouse/macOS you tested on.

Ground rules: no network code, no new permissions without a clear reason in the README, and
no third-party dependencies.

## License

[MIT](LICENSE)
