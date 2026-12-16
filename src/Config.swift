import Foundation

enum KeyNames {
    static let table: [String: Int64] = [
        // 英字・数字・記号 (kVK_ANSI_*)
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7,
        "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16,
        "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23,
        "equal": 24, "9": 25, "7": 26, "minus": 27, "8": 28, "0": 29,
        "right_bracket": 30, "o": 31, "u": 32, "left_bracket": 33, "i": 34,
        "p": 35, "return": 36, "l": 37, "j": 38, "quote": 39, "k": 40,
        "semicolon": 41, "backslash": 42, "comma": 43, "slash": 44, "n": 45,
        "m": 46, "period": 47, "tab": 48, "space": 49, "grave": 50,
        // 特殊キー
        "delete": 51, "backspace": 51, "escape": 53, "esc": 53,
        "forward_delete": 117, "up": 126, "down": 125, "left": 123, "right": 124,
        "home": 115, "end": 119, "page_up": 116, "page_down": 121,
        // 修飾キー (モードキー用)
        "command": 55, "left_command": 55, "right_command": 54,
        "shift": 56, "left_shift": 56, "right_shift": 60, "caps_lock": 57,
        "option": 58, "left_option": 58, "right_option": 61,
        "control": 59, "left_control": 59, "right_control": 62, "function": 63,
    ]
    static func code(_ name: String) -> Int64? {
        let token = name.lowercased()
        if let code = table[token] { return code }
        guard token.hasPrefix("keycode"), let code = UInt16(token.dropFirst("keycode".count)) else { return nil }
        return Int64(code)
    }
}

enum Modifier: String { case control, shift, option, command }

enum Action: String, CaseIterable {
    case moveUp, moveDown, moveLeft, moveRight, scroll, fast, slow
    case leftClick, middleClick, rightClick

    var defaultKey: String {
        switch self {
        case .moveUp: return "e"
        case .moveDown: return "d"
        case .moveLeft: return "s"
        case .moveRight: return "f"
        case .scroll: return "semicolon"
        case .fast: return "n"
        case .slow: return "m"
        case .leftClick: return "j"
        case .middleClick: return "k"
        case .rightClick: return "l"
        }
    }
}

typealias JSON = [String: Any]

// 各フィールドを独立に読む。型違いがあっても他の指定は有効。
struct MouseTuning: Encodable, Equatable {
    let reverseWheel: Bool
    let baseSpeed, scrollSpeed, tickHz: Double
    let slowMinMultiplier, slowMaxMultiplier, slowRampSeconds, fastMultiplier: Double

    init(_ values: JSON) {
        func number(_ key: String) -> Double? {
            guard let value = values[key] as? Double, value.isFinite else { return nil }
            return value
        }
        reverseWheel = values["reverseWheel"] as? Bool ?? false
        baseSpeed = number("baseSpeed") ?? 1536
        scrollSpeed = number("scrollSpeed") ?? 32
        // DispatchSourceTimer の間隔が 1ns 以上で Int に収まること。
        let hz = number("tickHz") ?? 0
        tickHz = (1..<Double(Int.max)).contains(1e9 / hz) ? hz : 60
        slowMinMultiplier = number("slowMinMultiplier") ?? 0.04
        slowMaxMultiplier = number("slowMaxMultiplier") ?? 1
        slowRampSeconds = number("slowRampSeconds").flatMap { $0 > 0 ? $0 : nil } ?? 1.5
        fastMultiplier = number("fastMultiplier") ?? 2
    }
}

struct Config: Equatable {
    private static let mode = "right_shift"
    private static let trigger = Modifier.control
    private static let caps = true
    private static let bindings = ["e":"up", "d":"down", "s":"left", "f":"right",
                                   "left_bracket":"escape", "h":"delete"]

    let tuning: MouseTuning
    let modeKeyCode: Int64
    let mouseBindings: [Int64: Action]
    let remapModifier: Modifier
    let remapTable: [Int64: Int64]
    let capsToControl: Bool

    init(_ root: JSON = [:]) {
        tuning = MouseTuning(root["mouse"] as? JSON ?? [:])
        let mouse = root["mouseMode"] as? JSON ?? [:]
        modeKeyCode = (mouse["modeKey"] as? String).flatMap(KeyNames.code) ?? KeyNames.code(Self.mode)!
        func actions(_ fields: JSON) -> [Int64: Action] {
            var result = [Int64: Action]()
            for action in Action.allCases {
                let name = fields[action.rawValue] as? String ?? action.defaultKey
                if let key = KeyNames.code(name) { result[key] = action }
            }
            return result
        }
        mouseBindings = actions(mouse)

        let remap = root["remap"] as? JSON ?? [:]
        remapModifier = (remap["modifier"] as? String).flatMap { Modifier(rawValue: $0.lowercased()) } ?? Self.trigger
        func table(_ fields: JSON) -> [Int64: Int64] {
            var result = [Int64: Int64]()
            for (name, value) in fields {
                if let key = KeyNames.code(name), let output = value as? String, let code = KeyNames.code(output) {
                    result[key] = code
                }
            }
            return result
        }
        // Omission uses defaults. An explicit empty table turns key replacement off.
        let bindings = remap["bindings"] as? JSON
        let mapped = table(bindings ?? [:])
        remapTable = mapped.isEmpty && bindings?.isEmpty != true ? table(Self.bindings) : mapped
        capsToControl = (root["capsLock"] as? JSON)?["remapToControl"] as? Bool ?? Self.caps
    }

    static func load(from data: Data) -> Config {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? JSON else {
            NSLog("[remap] config.json を解析できないため既定値を使用します")
            return Config()
        }
        return Config(root)
    }

    static let defaultFileContents: String = {
        struct File: Encodable {
            struct Remap: Encodable {
                let modifier = Config.trigger.rawValue
                let bindings = Config.bindings
            }
            let mouse = MouseTuning([:])
            var mouseMode = ["modeKey": Config.mode]
            let remap = Remap()
            let capsLock = ["remapToControl": Config.caps]
        }
        var file = File()
        for action in Action.allCases { file.mouseMode[action.rawValue] = action.defaultKey }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return String(decoding: try! encoder.encode(file), as: UTF8.self) + "\n"
    }()
}
