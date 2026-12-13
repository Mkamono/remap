import CoreGraphics

// 通常のホイールだけを対象とする。連続入力、ジェスチャ、慣性、アプリ生成の入力は通す。
func reverseMouseWheel(_ event: CGEvent) {
    guard event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0,
          event.getIntegerValueField(.scrollWheelEventScrollPhase) == 0,
          event.getIntegerValueField(.scrollWheelEventMomentumPhase) == 0,
          event.getIntegerValueField(.eventSourceUnixProcessID) == 0 else { return }

    // 行単位の値を書き換えると他の単位も再計算される。元の精度と加速を保つ。
    func reverse(_ lines: CGEventField, _ fixed: CGEventField, _ points: CGEventField) {
        let delta = event.getIntegerValueField(lines)
        let fraction = event.getDoubleValueField(fixed)
        let pixels = event.getIntegerValueField(points)
        event.setIntegerValueField(lines, value: -delta)
        event.setDoubleValueField(fixed, value: -fraction)
        event.setIntegerValueField(points, value: -pixels)
    }
    reverse(.scrollWheelEventDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventPointDeltaAxis1)
    reverse(.scrollWheelEventDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2, .scrollWheelEventPointDeltaAxis2)
}
