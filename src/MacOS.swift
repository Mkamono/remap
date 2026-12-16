import Cocoa
import IOKit.hid

private extension Modifier {
    var mask: CGEventFlags {
        switch self {
        case .control: return .maskControl
        case .option: return .maskAlternate
        case .command: return .maskCommand
        case .shift: return .maskShift
        }
    }
}

private extension Button {
    var events: (button: CGMouseButton, down: CGEventType, up: CGEventType, drag: CGEventType) {
        switch self {
        case .left: return (.left, .leftMouseDown, .leftMouseUp, .leftMouseDragged)
        case .right: return (.right, .rightMouseDown, .rightMouseUp, .rightMouseDragged)
        case .middle: return (.center, .otherMouseDown, .otherMouseUp, .otherMouseDragged)
        }
    }
}

final class Input {
    private var engine = Engine()
    private var tap: CFMachPort?
    private var timer: DispatchSourceTimer?
    private var clicks = [Button: Click]()
    private var screens = [CGRect]()
    private var now: Double { ProcessInfo.processInfo.systemUptime }
    private var position: CGPoint { CGEvent(source: nil)?.location ?? .zero }
    private(set) var enabled = true
    var capsEnabled: Bool { enabled && engine.config.capsToControl }

    func updateScreens() {
        screens = NSScreen.screens.compactMap {
            guard let id = $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 else { return nil }
            return CGDisplayBounds(id)
        }
    }

    func configure(_ config: Config) {
        for button in engine.configure(config) { post(button, false) }
        syncTimer()
    }

    func setEnabled(_ value: Bool) {
        enabled = value
        if !value { reset() }
    }

    func reset() {
        setMode(false)
        for (code, modifier) in engine.releaseKeys() {
            let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: false)
            up?.flags.remove(modifier.mask)
            up?.post(tap: .cgAnnotatedSessionEventTap)
        }
        clicks.removeAll()
    }

    func checkAccess() {
        guard AXIsProcessTrusted() else {
            if let tap {
                reset()
                CFMachPortInvalidate(tap)
                self.tap = nil
            }
            return
        }
        if let tap, CFMachPortIsValid(tap) {
            if !CGEvent.tapIsEnabled(tap: tap) {
                reset()
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return
        }
        if tap != nil { reset() }
        let mask = [CGEventType.keyDown, .keyUp, .flagsChanged, .scrollWheel].reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                eventsOfInterest: mask, callback: { _, type, event, context in
            let input = Unmanaged<Input>.fromOpaque(context!).takeUnretainedValue()
            return input.handle(type, event) ? .passUnretained(event) : nil
        }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap else { NSLog("[remap] CGEventTap を作成できません"); return }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    // NX_DEVICE*KEYMASK で左右を区別する。
    private static let bits: [Int64: UInt64] = [
        59: 1, 56: 2, 60: 4, 55: 8, 54: 16, 58: 32, 61: 64, 62: 0x2000,
        63: CGEventFlags.maskSecondaryFn.rawValue, 57: CGEventFlags.maskAlphaShift.rawValue
    ]

    func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            reset()
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return true
        }
        if type == .scrollWheel {
            if enabled && engine.config.tuning.reverseWheel { reverseMouseWheel(event) }
            return true
        }
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        let down = type == .keyDown
        let repeating = down && event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        if enabled && code == engine.config.modeKeyCode {
            if type == .flagsChanged {
                guard let bit = Self.bits[code] else { return true }
                setMode(event.flags.rawValue & bit != 0)
            } else if !repeating {
                setMode(down)
            }
            return false
        }
        if type == .flagsChanged { return true }
        let output = engine.key(code, down: down, trigger: enabled && event.flags.contains(engine.config.remapModifier.mask),
                                now: now, repeating: repeating)
        switch output {
        case .pass: return true
        case .replace(let key, let modifier):
            event.setIntegerValueField(.keyboardEventKeycode, value: key)
            event.flags.remove(modifier.mask)
            return true
        case .button(let button, let pressed): post(button, pressed)
        case .consume: syncTimer()
        }
        return false
    }

    private func setMode(_ pressed: Bool) {
        for button in engine.mode(pressed) { post(button, false) }
        syncTimer()
    }

    private func syncTimer() {
        guard engine.moving else {
            timer?.cancel()
            timer = nil
            return
        }
        guard timer == nil else { return }
        let source = DispatchSource.makeTimerSource(queue: .main)
        source.schedule(deadline: .now(), repeating: 1 / engine.config.tuning.tickHz)
        source.setEventHandler { [weak self] in self?.tick() }
        timer = source
        source.resume()
    }

    private func tick() {
        switch engine.tick(now: now) {
        case let .move(dx, dy, drag):
            let p = position
            let target = constrained(CGPoint(x: p.x + dx, y: p.y + dy), from: p, screens: screens)
            CGEvent(mouseEventSource: nil, mouseType: drag?.events.drag ?? .mouseMoved,
                    mouseCursorPosition: target, mouseButton: drag?.events.button ?? .left)?.post(tap: .cghidEventTap)
        case let .scroll(vertical, horizontal):
            CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                    wheel1: vertical, wheel2: horizontal, wheel3: 0)?.post(tap: .cghidEventTap)
        case nil: break
        }
    }

    private func post(_ button: Button, _ down: Bool) {
        let p = position
        if down {
            clicks[button] = Click(previous: clicks[button], time: now, position: p, interval: NSEvent.doubleClickInterval)
        }
        let types = button.events
        let event = CGEvent(mouseEventSource: nil, mouseType: down ? types.down : types.up,
                            mouseCursorPosition: p, mouseButton: types.button)
        event?.setIntegerValueField(.mouseEventClickState, value: clicks[button]?.count ?? 1)
        event?.post(tap: .cghidEventTap)
    }
}

// キーボードごとに Caps の割り当てだけを差し替え、他のマッピングは維持する。
final class CapsLock {
    private let property = "UserKeyMapping" as CFString
    private let src = "HIDKeyboardModifierMappingSrc"
    private let dst = "HIDKeyboardModifierMappingDst"
    private let caps = 0x700000039
    private var originals = [UInt64: [[String: Int]]]()

    func apply(_ enabled: Bool) {
        if !enabled && originals.isEmpty { return }
        let mapping = [src: caps, dst: 0x7000000E0]
        // 同じクライアントでは再接続前のサービスが残るため、列挙ごとに作り直す。
        let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
        let devices = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] ?? []
        for device in devices where IOHIDServiceClientConformsTo(device, 1, 6) != 0 {
            guard let id = IOHIDServiceClientGetRegistryID(device) as? UInt64 else { continue }
            let value = IOHIDServiceClientCopyProperty(device, property)
            guard value == nil || value is [[String: Int]] else { continue }
            let entries = value as? [[String: Int]] ?? []
            let current = entries.filter { $0[src] == caps }
            if enabled && current == [mapping] { continue }
            if !enabled && (originals[id] == nil || current != [mapping]) { continue }
            let next = entries.filter { $0[src] != caps } + (enabled ? [mapping] : originals[id] ?? [])
            guard IOHIDServiceClientSetProperty(device, property, next as NSArray) else {
                NSLog("[remap] Caps Lock の設定に失敗しました")
                continue
            }
            if enabled && originals[id] == nil { originals[id] = current }
            if !enabled { originals[id] = nil }
        }
    }
}
