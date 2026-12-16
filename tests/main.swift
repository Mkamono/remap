import CoreGraphics
import Foundation

func config(_ json: String) -> Config { Config.load(from: Data(json.utf8))! }

precondition(Config.load(from: Data("{".utf8)) == nil)
for invalid in [
    #"{"remap":{"bindings":{"a":"escappp"}}}"#,
    #"{"remap":{"bindings":{"a":"esc","not_a_key":"up"}}}"#,
    #"{"remap":{"bindings":{"a":"esc","keycode0":"down"}}}"#,
    #"{"remap":{"bindings":{"a":false}}}"#,
    #"{"remap":{"modifier":"contrl"}}"#,
    #"{"mouseMode":{"modeKey":"right_shft"}}"#,
    #"{"mouseMode":{"fast":"invalid"}}"#
] {
    precondition(Config.load(from: Data(invalid.utf8)) == nil)
}
let defaults = Config()
let arrows: [Int64: Int64] = [14: 126, 2: 125, 1: 123, 3: 124, 33: 53, 4: 51]
for c in [defaults, config(Config.defaultFileContents), config("{}"),
          config(#"{"mouse":{"tickHz":0,"slowRampSeconds":-1}}"#)] {
    precondition(c.remapTable == arrows && c.modeKeyCode == 60 && c.capsToControl)
    precondition(c.mouseBindings.count == 10 && c.tuning.tickHz == 60)
    precondition(c.tuning.baseSpeed == 1536 && c.tuning.scrollSpeed == 32)
    precondition(c.tuning.fastMultiplier == 2 && c.tuning.slowMinMultiplier == 0.04)
    precondition(c.tuning.slowRampSeconds == 1.5 && c.tuning.slowMaxMultiplier == 1)
}
let custom = config(#"""
{
  "mouse":{"baseSpeed":42,"tickHz":"oops"},
  "mouseMode":{"modeKey":"Right_Command","moveUp":"Q","fast":""},
  "remap":{"modifier":"OPTION","bindings":{"A":"esc","z":"backspace"}},
  "capsLock":{"remapToControl":false}
}
"""#)
precondition(custom.tuning.baseSpeed == 42 && custom.tuning.tickHz == 60)
precondition(custom.mouseBindings[12] != nil && custom.mouseBindings[14] == nil)
precondition(custom.mouseBindings[45] == nil && custom.mouseBindings[46] != nil)
precondition(custom.modeKeyCode == 54 && !custom.capsToControl)
precondition(custom.remapTable == [0:53, 6:51])
precondition(custom.remapModifier == .option)
precondition(config(Config.defaultFileContents) == defaults)
precondition(config(#"{"mouseMode":{"moveLeft":"e","moveUp":"s"}}"#).mouseBindings[14] == .moveLeft)
precondition(config(#"{"mouseMode":{"moveLeft":"e","moveUp":"s"}}"#).mouseBindings[1] == .moveUp)

// メニューと設定の両方が有効な場合だけ、定期更新・再接続時にも Caps Lock を変換する。
let input = Input()
precondition(input.capsEnabled)
input.setEnabled(false)
precondition(!input.capsEnabled)
input.configure(defaults)
precondition(!input.capsEnabled)
input.setEnabled(true)
precondition(input.capsEnabled)
input.configure(custom)
input.setEnabled(false)
input.setEnabled(true)
precondition(!input.capsEnabled)

var engine = Engine()
@discardableResult
func press(_ code: Int64, _ down: Bool = true, trigger: Bool = false,
           time: Double = 0, repeating: Bool = false) -> Engine.Output {
    engine.key(code, down: down, trigger: trigger, now: time, repeating: repeating)
}
for (k, v) in arrows {
    precondition(press(k, trigger: true) == .replace(v, .control))
    precondition(press(k, repeating: true) == .replace(v, .control))
    precondition(press(k, false) == .replace(v, .control))
    precondition(press(k, false) == .pass)
}
precondition(press(14) == .pass)
precondition(press(14, trigger: true) == .replace(126, .control))
precondition(engine.mode(true).isEmpty)
precondition(engine.configure(custom).isEmpty)
precondition(press(14, false) == .replace(126, .control))
precondition(press(0, trigger: true) == .replace(53, .option))
precondition(engine.releaseKeys().map { $0.0 } == [53])
precondition(engine.releaseKeys().isEmpty)
precondition(press(0, repeating: true) == .consume)
precondition(press(0, false) == .consume)
precondition(engine.configure(defaults).isEmpty)
_ = engine.mode(true)
precondition(press(14, trigger: true) == .consume)
press(3)
precondition(engine.tick(now: 0) == .move(25.6, -25.6, nil))
press(45)
precondition(engine.tick(now: 0) == .move(51.2, -51.2, nil))
press(41)
precondition(engine.tick(now: 0) == .scroll(64, -64))
press(46, time: 2)
precondition(engine.tick(now: 2) == .scroll(1, -1))
press(46, time: 2.5, repeating: true)
precondition(engine.tick(now: 2.75) == .scroll(17, -17))
precondition(engine.tick(now: 4) == .scroll(32, -32))
press(3, false)
press(14, false)
precondition(!engine.moving && engine.tick(now: 4) == nil)
press(1, time: 5)
precondition(engine.tick(now: 5) == .scroll(0, 1))
press(3)
press(2)
precondition(engine.tick(now: 9) == .scroll(-32, 0))
precondition(engine.mode(false).isEmpty && !engine.moving)
precondition(press(2, repeating: true) == .consume)
precondition(press(2, false) == .consume)
for (k, b) in [(Int64(38),Button.left),(40,.middle),(37,.right)] {
    _ = engine.mode(true)
    precondition(press(k) == .button(b, true))
    precondition(press(k, repeating: true) == .consume)
    press(3)
    precondition(engine.tick(now: 0) == .move(25.6, 0, b))
    precondition(engine.mode(false) == [b])
    precondition(press(k, false) == .consume && !engine.moving)
    _ = engine.mode(true)
    precondition(press(k) == .button(b, true))
    precondition(press(k, false) == .button(b, false))
}
let first = Click(previous: nil, time: 1, position: .zero, interval: 0.5)
precondition(Click(previous: first, time: 1.5, position: CGPoint(x: 3, y: 3), interval: 0.5).count == 2)
precondition(Click(previous: first, time: 1.1, position: CGPoint(x: 4, y: 0), interval: 0.5).count == 1)
precondition(Click(previous: first, time: 1.6, position: .zero, interval: 0.5).count == 1)

let screens = [CGRect(x: 0, y: 0, width: 100, height: 100), CGRect(x: -100, y: 50, width: 100, height: 100)]
func edge(_ x: Double, _ y: Double) -> CGPoint {
    constrained(CGPoint(x: x, y: y), from: CGPoint(x: 5, y: 40), screens: screens)
}
precondition(edge(-5, 50) == CGPoint(x: -5, y: 50))
precondition(edge(-5, 49) == CGPoint(x: 0, y: 49))
precondition(edge(100, -10) == CGPoint(x: 99, y: 0))

_ = engine.mode(true)
press(14)
press(38)
precondition(engine.configure(defaults).isEmpty && engine.moving)
precondition(engine.configure(custom) == [.left] && !engine.moving)
precondition(press(38, false) == .consume && press(14, false) == .consume)
precondition(press(12) == .pass)
precondition(config(#"{"mouse":{"tickHz":1e-99}}"#).tuning.tickHz == 60)

// 実際のイベントタップも入力権限も不要。合成したイベントは外部に送らない。
precondition(!defaults.tuning.reverseWheel)
precondition(config(#"{"mouse":{"reverseWheel":true}}"#).tuning.reverseWheel)
func wheel() -> CGEvent {
    let event = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2,
                        wheel1: 3, wheel2: -2, wheel3: 0)!
    event.setIntegerValueField(.eventSourceUnixProcessID, value: 0)
    event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: 3.25)
    event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: 47)
    event.flags = [.maskShift]
    return event
}
func deltas(_ e: CGEvent) -> [Double] {
    [Double(e.getIntegerValueField(.scrollWheelEventDeltaAxis1)),
     Double(e.getIntegerValueField(.scrollWheelEventDeltaAxis2)),
     e.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1),
     e.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2),
     Double(e.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)),
     Double(e.getIntegerValueField(.scrollWheelEventPointDeltaAxis2))]
}
let mouse = wheel()
let before = deltas(mouse)
reverseMouseWheel(mouse)
precondition(deltas(mouse) == before.map { -$0 } && mouse.flags == .maskShift)
reverseMouseWheel(mouse)
precondition(deltas(mouse) == before)
for field: CGEventField in [.scrollWheelEventIsContinuous, .scrollWheelEventScrollPhase,
                            .scrollWheelEventMomentumPhase, .eventSourceUnixProcessID] {
    let event = wheel()
    event.setIntegerValueField(field, value: 1)
    let values = deltas(event)
    reverseMouseWheel(event)
    precondition(deltas(event) == values)
}
let pixel = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                    wheel1: 32, wheel2: -32, wheel3: 0)!
let original = deltas(pixel)
reverseMouseWheel(pixel)
precondition(deltas(pixel) == original)
print("Config, keyboard, mouse, display and wheel tests passed")

var plain = Engine()
precondition(plain.key(14, down:true, trigger:false, now:0) == .pass)
precondition(plain.key(14, down:true, trigger:true, now:0.5, repeating:true) == .pass)
_ = plain.mode(true)
precondition(plain.key(14, down:true, trigger:false, now:0.6, repeating:true) == .pass)
precondition(plain.tick(now:0.7) == nil)
precondition(plain.key(14, down:false, trigger:true, now:0.8) == .pass)

let plainMode = config(#"{"mouseMode":{"modeKey":"keycode122"},"remap":{"bindings":{}}}"#)
precondition(plainMode.remapTable.isEmpty && plainMode.modeKeyCode == 122)
precondition(KeyNames.code("keycode65536") == nil)
precondition(config(#"{"remap":{"bindings":{"keycode76":"keycode122"}}}"#).remapTable == [76:122])
let disabled = Dictionary(uniqueKeysWithValues: Action.allCases.map { ($0.rawValue, "") })
precondition(Config(["mouseMode":disabled])?.mouseBindings.isEmpty == true)
let normalKey = Input()
normalKey.configure(plainMode)
func event(_ code: CGKeyCode, _ down: Bool) -> Bool {
    let e = CGEvent(keyboardEventSource:nil, virtualKey:code, keyDown:down)!
    return normalKey.handle(down ? .keyDown : .keyUp, e)
}
precondition(!event(122,true))
precondition(!event(41,true) && !event(41,false))
precondition(!event(122,false))
precondition(event(41,true) && event(41,false))
normalKey.setEnabled(false)
precondition(event(122,true) && event(122,false))
print("Ordinary mode key and empty bindings passed")
