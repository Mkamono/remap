import Foundation
import CoreGraphics

enum Button { case left, right, middle }

extension Action {
    var button: Button? {
        switch self {
        case .leftClick: return .left
        case .rightClick: return .right
        case .middleClick: return .middle
        default: return nil
        }
    }
}

enum Motion: Equatable {
    case move(Double, Double, Button?)
    case scroll(Int32, Int32)
}

struct Engine {
    enum Output: Equatable {
        case pass, consume
        case replace(Int64, Modifier)
        case button(Button, Bool)
    }

    private enum Held: Equatable {
        case mapped(Int64, Modifier)
        case mouse(Action)
        case suppressed // モード解除後、物理キーを離すまでリピートを捨てる
    }

    private(set) var config = Config()
    private var mouseMode = false
    private var held: [Int64: Held] = [:]
    private var rampStart = 0.0

    private func active(_ action: Action) -> Bool { held.values.contains(.mouse(action)) }
    var moving: Bool { active(.moveUp) || active(.moveDown) || active(.moveLeft) || active(.moveRight) }

    mutating func configure(_ next: Config) -> [Button] {
        guard next != config else { return [] }
        let keepMode = mouseMode && config.modeKeyCode == next.modeKeyCode
        let buttons = mode(false)
        config = next
        mouseMode = keepMode
        return buttons
    }

    mutating func mode(_ pressed: Bool) -> [Button] {
        mouseMode = pressed
        guard !pressed else { return [] }
        var release = [Button]()
        for (key, value) in held {
            guard case let .mouse(action) = value else { continue }
            if let button = action.button { release.append(button) }
            held[key] = .suppressed
        }
        return release
    }

    // 割り当ては最初の down で確定。修飾キーや設定が変わっても up は対にする。
    mutating func key(_ code: Int64, down: Bool, trigger: Bool, now: Double, repeating: Bool = false) -> Output {
        if down && !repeating && held[code] == .suppressed { held[code] = nil }
        if let prior = held[code] {
            if !down { held[code] = nil }
            switch prior {
            case let .mapped(key, modifier): return .replace(key, modifier)
            case let .mouse(action):
                if !down, let button = action.button { return .button(button, false) }
                return .consume
            case .suppressed: return .consume
            }
        }
        // Untracked repeats belong to a key whose initial down passed through.
        guard down, !repeating else { return .pass }
        if mouseMode, let action = config.mouseBindings[code] {
            if !moving || action == .slow { rampStart = now }
            held[code] = .mouse(action)
            if let button = action.button { return .button(button, true) }
            return .consume
        }
        if trigger, let key = config.remapTable[code] {
            held[code] = .mapped(key, config.remapModifier)
            return .replace(key, config.remapModifier)
        }
        return .pass
    }

    mutating func releaseKeys() -> [(Int64, Modifier)] {
        var release = [(Int64, Modifier)]()
        for (key, value) in held {
            if case let .mapped(output, modifier) = value {
                release.append((output, modifier))
                held[key] = .suppressed
            }
        }
        return release
    }

    func tick(now: Double) -> Motion? {
        guard moving else { return nil }
        let t = config.tuning
        let speed: Double
        if active(.slow) {
            let progress = min(max((now - rampStart) / t.slowRampSeconds, 0), 1)
            speed = t.slowMinMultiplier + (t.slowMaxMultiplier - t.slowMinMultiplier) * progress
        } else {
            speed = active(.fast) ? t.fastMultiplier : 1
        }
        func axis(_ positive: Action, _ negative: Action) -> Double {
            (active(positive) ? 1 : 0) - (active(negative) ? 1 : 0)
        }
        let x = axis(.moveRight, .moveLeft), y = axis(.moveDown, .moveUp)
        if active(.scroll) {
            guard let amount = Int32(exactly: (t.scrollSpeed * speed).rounded()), amount != Int32.min else { return nil }
            return .scroll(-Int32(y) * amount, -Int32(x) * amount)
        }
        let step = t.baseSpeed * speed / t.tickHz
        guard step.isFinite else { return nil }
        let drag = [Action.leftClick, .rightClick, .middleClick].first(where: active)?.button
        return .move(x * step, y * step, drag)
    }
}

struct Click {
    let time: Double
    let position: CGPoint
    let count: Int64

    init(previous: Click?, time: Double, position: CGPoint, interval: Double) {
        self.time = time
        self.position = position
        if let last = previous, time - last.time <= interval,
           abs(last.position.x - position.x) < 4, abs(last.position.y - position.y) < 4 {
            count = last.count + 1
        } else {
            count = 1
        }
    }
}

// 階段状の配置でも隣の画面に移れるよう、X を確定してから Y を制限する。
func constrained(_ target: CGPoint, from current: CGPoint, screens: [CGRect]) -> CGPoint {
    if screens.isEmpty || screens.contains(where: { $0.contains(target) }) { return target }
    func nearest(_ value: CGFloat, _ spans: [Range<CGFloat>]) -> CGFloat? {
        spans.map { $0.contains(value) ? value : min(max(value, $0.lowerBound), $0.upperBound - 1) }
            .min { abs($0 - value) < abs($1 - value) }
    }
    let rows = screens.filter { ($0.minY..<$0.maxY).contains(current.y) }
    let x = nearest(target.x, rows.map { $0.minX..<$0.maxX }) ?? current.x
    let columns = screens.filter { ($0.minX..<$0.maxX).contains(x) }
    let y = nearest(target.y, columns.map { $0.minY..<$0.maxY }) ?? current.y
    return CGPoint(x: x, y: y)
}
