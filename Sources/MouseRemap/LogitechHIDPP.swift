import Foundation
import IOKit.hid

/// Talks Logitech's HID++ 2.0 protocol to Bluetooth mice, to make the gesture (thumb) button usable.
///
/// What it sends to the mouse, and nothing else:
///   1. "Which slot holds feature 0x1B04 (Reprogrammable Controls)?"
///   2. "Divert control 0x00C3 (gesture button) to software, plus raw movement while it's held."
///      (On quit: "stop diverting".)
/// The mouse then reports gesture-button presses and movement to us instead of acting on them.
/// Diversion is not saved on the mouse: it resets when the mouse reconnects or powers off.
///
/// Protocol references: Solaar / libratbag documentation of HID++ 2.0 feature 0x1B04.
final class LogitechHIDPP {
    /// Fired with "gesture", "gestureUp", "gestureDown", "gestureLeft" or "gestureRight".
    var onGesture: ((String) -> Void)?
    /// Fired whenever the status text changes (for the menu).
    var onStatus: ((String) -> Void)?
    /// How far (in raw mouse counts) you must move while holding the button to count as a swipe.
    var swipeThreshold = 60

    private var manager: IOHIDManager?
    private var devices: [HIDPPDevice] = []

    // HID++ constants
    static let longReportID: UInt8 = 0x11      // Bluetooth devices use only 20-byte "long" reports
    static let shortReportID: UInt8 = 0x10
    static let directDevice: UInt8 = 0xFF      // device index for a mouse connected straight over Bluetooth
    static let softwareID: UInt8 = 0x0B        // any non-zero 4-bit id; replies echo it, notifications have 0
    static let featureReprogControls: UInt16 = 0x1B04
    static let gestureButtonCID: UInt16 = 0x00C3

    // setCidReporting flags
    static let divertOnWithRawXY: UInt8 = 0x33  // divert + divertValid + rawXY + rawXYValid
    static let divertOnOnly: UInt8 = 0x03       // divert + divertValid
    static let divertOff: UInt8 = 0x22          // divertValid + rawXYValid, both off

    func start() {
        // Opening a mouse's HID interface needs Input Monitoring. This shows the prompt once.
        _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)

        let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        // Logitech vendor id + the vendor-specific collection that carries HID++ over Bluetooth.
        let match: [String: Any] = [
            kIOHIDVendorIDKey: 0x046D,
            kIOHIDDeviceUsagePageKey: 0xFF43,
        ]
        IOHIDManagerSetDeviceMatching(m, match as CFDictionary)

        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(m, { ctx, _, _, device in
            Unmanaged<LogitechHIDPP>.fromOpaque(ctx!).takeUnretainedValue().added(device)
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(m, { ctx, _, _, device in
            Unmanaged<LogitechHIDPP>.fromOpaque(ctx!).takeUnretainedValue().removed(device)
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(m, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone))
        manager = m

        // Devices that couldn't be opened yet (no permission) are retried until it's granted.
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            self?.devices.filter { !$0.opened }.forEach { $0.setUp() }
        }
        updateStatus()
    }

    /// Re-apply diversion, e.g. after the Mac wakes (the mouse may have reset it).
    func reapply() {
        devices.forEach { $0.setUp() }
    }

    /// Hand the gesture button back to the mouse (called on quit).
    func stop() {
        devices.forEach { $0.undivert() }
    }

    // MARK: Device tracking

    private func added(_ device: IOHIDDevice) {
        guard !devices.contains(where: { CFEqual($0.device, device) }) else { return }
        let d = HIDPPDevice(device: device, owner: self)
        devices.append(d)
        d.setUp()
        updateStatus()
    }

    private func removed(_ device: IOHIDDevice) {
        devices.removeAll { CFEqual($0.device, device) }
        updateStatus()
    }

    fileprivate func updateStatus() {
        let text: String
        if let ready = devices.first(where: { $0.ready }) {
            text = "Gesture button: ready (\(ready.name))"
        } else if devices.contains(where: { $0.needsPermission }) {
            text = "Gesture button: allow Input Monitoring"
        } else if devices.isEmpty {
            text = "Gesture button: no Logitech mouse connected"
        } else {
            text = "Gesture button: setting up…"
        }
        onStatus?(text)
    }

    fileprivate func fire(_ name: String) {
        onGesture?(name)
    }
}

/// One connected Logitech HID++ device (the MX Master, or e.g. a Logitech keyboard,
/// which simply rejects the gesture-button request and is then ignored).
private final class HIDPPDevice {
    let device: IOHIDDevice
    let name: String
    weak var owner: LogitechHIDPP?
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)

    var opened = false
    var needsPermission = false
    var ready = false
    private var callbackRegistered = false
    private var reprogIndex: UInt8?
    private var flagsTried: UInt8 = LogitechHIDPP.divertOnWithRawXY

    // Gesture state
    private var held = false
    private var swiped = false
    private var dx = 0
    private var dy = 0

    init(device: IOHIDDevice, owner: LogitechHIDPP) {
        self.device = device
        self.owner = owner
        name = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "Logitech device"
    }

    deinit {
        buffer.deallocate()
    }

    func setUp() {
        if !opened {
            let result = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
            guard result == kIOReturnSuccess else {
                needsPermission = (result == kIOReturnNotPermitted)
                owner?.updateStatus()
                return
            }
            opened = true
            needsPermission = false
        }
        if !callbackRegistered {
            let ctx = Unmanaged.passUnretained(self).toOpaque()
            IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, { ctx, _, _, _, reportID, report, length in
                let me = Unmanaged<HIDPPDevice>.fromOpaque(ctx!).takeUnretainedValue()
                me.received(reportID: reportID, bytes: Array(UnsafeBufferPointer(start: report, count: length)))
            }, ctx)
            callbackRegistered = true
        }
        ready = false
        flagsTried = LogitechHIDPP.divertOnWithRawXY
        // Step 1: ask the root feature (index 0, function 0) where 0x1B04 lives.
        let f = LogitechHIDPP.featureReprogControls
        send(feature: 0x00, function: 0, params: [UInt8(f >> 8), UInt8(f & 0xFF)])
    }

    func undivert() {
        guard opened, let index = reprogIndex else { return }
        setCidReporting(index: index, flags: LogitechHIDPP.divertOff)
    }

    // MARK: Sending

    private func setCidReporting(index: UInt8, flags: UInt8) {
        let cid = LogitechHIDPP.gestureButtonCID
        // function 3 = setCidReporting(cid, flags, remap=0)
        send(feature: index, function: 3, params: [UInt8(cid >> 8), UInt8(cid & 0xFF), flags, 0, 0])
    }

    private func send(feature: UInt8, function: UInt8, params: [UInt8]) {
        var report = [UInt8](repeating: 0, count: 20)
        report[0] = LogitechHIDPP.longReportID
        report[1] = LogitechHIDPP.directDevice
        report[2] = feature
        report[3] = (function << 4) | LogitechHIDPP.softwareID
        for (i, p) in params.prefix(16).enumerated() { report[4 + i] = p }
        let result = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput,
                                          CFIndex(LogitechHIDPP.longReportID), report, report.count)
        if result != kIOReturnSuccess {
            NSLog("MouseRemap: HID++ send to \(name) failed (0x\(String(UInt32(bitPattern: result), radix: 16)))")
        }
    }

    // MARK: Receiving

    private func received(reportID: UInt32, bytes: [UInt8]) {
        guard reportID == UInt32(LogitechHIDPP.longReportID) || reportID == UInt32(LogitechHIDPP.shortReportID)
        else { return }
        // Some paths include the report id as the first byte, some don't.
        var msg = bytes[...]
        if let first = msg.first, UInt32(first) == reportID { msg = msg.dropFirst() }
        guard msg.count >= 4 else { return }
        let m = Array(msg) // [deviceIndex, featureIndex, function<<4 | swID, params...]
        let feature = m[1]
        let function = m[2] >> 4
        let sw = m[2] & 0x0F
        let params = Array(m[3...])

        // HID++ 2.0 error reply: [0xFF, origFeature, origFunc|sw, errorCode]
        if feature == 0xFF {
            if params.count >= 2, params[0] == reprogIndex, params[1] >> 4 == 3,
               flagsTried == LogitechHIDPP.divertOnWithRawXY, let index = reprogIndex {
                // Device can't divert movement: fall back to plain click diversion.
                flagsTried = LogitechHIDPP.divertOnOnly
                setCidReporting(index: index, flags: flagsTried)
            }
            return
        }

        // Reply to step 1: feature index for 0x1B04 (0 = not supported).
        if feature == 0x00, function == 0, sw == LogitechHIDPP.softwareID {
            guard let index = params.first, index != 0 else { return }
            reprogIndex = index
            setCidReporting(index: index, flags: flagsTried)
            return
        }

        guard let index = reprogIndex, feature == index else { return }

        // Reply to step 2: the mouse accepted the diversion.
        if function == 3, sw == LogitechHIDPP.softwareID {
            let cid = params.count >= 2 ? (UInt16(params[0]) << 8 | UInt16(params[1])) : 0
            if cid == LogitechHIDPP.gestureButtonCID, flagsTried != LogitechHIDPP.divertOff {
                ready = true
                owner?.updateStatus()
            }
            return
        }

        guard sw == 0 else { return } // the rest are notifications from the mouse

        if function == 0 {
            // divertedButtonsEvent: up to 4 currently-pressed CIDs, 2 bytes each.
            var pressed = false
            for i in stride(from: 0, to: min(params.count, 8) - 1, by: 2)
            where (UInt16(params[i]) << 8 | UInt16(params[i + 1])) == LogitechHIDPP.gestureButtonCID {
                pressed = true
            }
            if pressed && !held {
                held = true; swiped = false; dx = 0; dy = 0
            } else if !pressed && held {
                held = false
                if !swiped { owner?.fire("gesture") }
            }
        } else if function == 1, held, !swiped, params.count >= 4 {
            // divertedRawMouseXY: dx, dy as signed big-endian 16-bit values.
            dx += Int(Int16(bitPattern: UInt16(params[0]) << 8 | UInt16(params[1])))
            dy += Int(Int16(bitPattern: UInt16(params[2]) << 8 | UInt16(params[3])))
            let threshold = owner?.swipeThreshold ?? 60
            if max(abs(dx), abs(dy)) >= threshold {
                swiped = true
                if abs(dx) > abs(dy) {
                    owner?.fire(dx > 0 ? "gestureRight" : "gestureLeft")
                } else {
                    owner?.fire(dy > 0 ? "gestureDown" : "gestureUp")
                }
            }
        }
    }
}
