import AppKit
import CoreGraphics

/// Listens to extra mouse buttons and scroll events, and rewrites them per the config.
/// Only "other" buttons (middle, back, forward, …) and scroll wheel events are touched;
/// left/right clicks and keyboard events are never seen by this tap.
final class EventTap {
    var config = Config()
    var enabled = true
    /// Called with the button name every time an extra button is pressed (for the menu).
    var onButton: ((String) -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    /// Buttons whose press we swallowed, so we also swallow the matching release/drag.
    private var swallowed = Set<Int64>()

    func start() -> Bool {
        let mask: CGEventMask =
            (1 << CGEventType.otherMouseDown.rawValue) |
            (1 << CGEventType.otherMouseUp.rawValue) |
            (1 << CGEventType.otherMouseDragged.rawValue) |
            (1 << CGEventType.scrollWheel.rawValue)

        let callback: CGEventTapCallBack = { _, type, event, refcon in
            let me = Unmanaged<EventTap>.fromOpaque(refcon!).takeUnretainedValue()
            return me.handle(type: type, event: event)
        }

        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap,
                                          place: .headInsertEventTap,
                                          options: .defaultTap,
                                          eventsOfInterest: mask,
                                          callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }

        self.tap = tap
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // macOS disables a tap that is slow or after secure input; just turn it back on.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }

        switch type {
        case .otherMouseDown:
            let number = event.getIntegerValueField(.mouseEventButtonNumber)
            let name = ButtonName.name(for: number)
            onButton?(name)
            guard enabled else { break }
            let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
            if let action = config.action(button: name, bundleID: bundleID) {
                swallowed.insert(number)
                Actions.perform(action)
                return nil
            }

        case .otherMouseUp, .otherMouseDragged:
            let number = event.getIntegerValueField(.mouseEventButtonNumber)
            if swallowed.contains(number) {
                if type == .otherMouseUp { swallowed.remove(number) }
                return nil
            }

        case .scrollWheel:
            guard enabled else { break }
            // Continuous = trackpad / Magic Mouse. Only flip real wheels.
            let continuous = event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0
            if !continuous {
                if config.reverseVerticalScroll { flip(event, axis: 1) }
                if config.reverseHorizontalScroll { flip(event, axis: 2) }
            }

        default:
            break
        }
        return Unmanaged.passUnretained(event)
    }

    private func flip(_ event: CGEvent, axis: Int) {
        let fields: [CGEventField] = axis == 1
            ? [.scrollWheelEventDeltaAxis1, .scrollWheelEventPointDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis1]
            : [.scrollWheelEventDeltaAxis2, .scrollWheelEventPointDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2]
        // Read the fixed-point delta as a double so fractional scroll amounts survive.
        for field in fields {
            event.setDoubleValueField(field, value: -event.getDoubleValueField(field))
        }
    }
}
