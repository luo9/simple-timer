import Foundation

/// 计时器状态机（纯值类型，不依赖 UI，便于测试）。
///
/// 所有计时都用一个锚点时间 `end` 表示：`offset = end - now`。
/// - `offset > 0`：倒计时中，剩余 `offset` 秒
/// - `offset <= 0`：已超时（或正向计时），已计 `-offset` 秒
///
/// 因此"倒计时归零后转正向计时"无需额外状态，"从 0 正向计时"等价于 `end = now`。
struct TimerModel: Equatable {
  enum State: Equatable {
    case idle
    case running(end: Date)
    case paused(offset: TimeInterval)
  }

  /// 决定显示颜色的阶段
  enum Phase: Equatable {
    case idle
    case counting   // 倒计时，剩余 ≥ 60 秒
    case warning    // 倒计时，最后 60 秒
    case overtime   // 超时 / 正向计时
    case paused
  }

  static let warningSeconds = 60

  private(set) var state = State.idle

  var isIdle: Bool { state == .idle }

  var isRunning: Bool {
    if case .running = state { return true }
    return false
  }

  // MARK: - Transitions

  mutating func startCountdown(seconds: Int, now: Date = .now) {
    state = .running(end: now.addingTimeInterval(TimeInterval(seconds)))
  }

  mutating func startCountUp(now: Date = .now) {
    state = .running(end: now)
  }

  mutating func togglePause(now: Date = .now) {
    switch state {
    case .idle:
      break

    case .running(let end):
      state = .paused(offset: end.timeIntervalSince(now))

    case .paused(let offset):
      state = .running(end: now.addingTimeInterval(offset))
    }
  }

  mutating func reset() {
    state = .idle
  }

  // MARK: - Queries

  func offset(at now: Date) -> TimeInterval {
    switch state {
    case .idle: 0
    case .running(let end): end.timeIntervalSince(now)
    case .paused(let offset): offset
    }
  }

  /// 倒计时向上取整（启动瞬间显示完整时长，归零瞬间即转超时），超时向下取整。
  func displaySeconds(at now: Date) -> Int {
    let offset = offset(at: now)
    return offset > 0 ? Int(offset.rounded(.up)) : Int((-offset).rounded(.down))
  }

  func phase(at now: Date) -> Phase {
    switch state {
    case .idle:
      return .idle

    case .paused:
      return .paused

    case .running:
      if offset(at: now) <= 0 { return .overtime }
      return displaySeconds(at: now) < Self.warningSeconds ? .warning : .counting
    }
  }

  /// 距离显示值下一次变化的时长。倒计时与超时两种情况恰好都等于 offset 的小数部分。
  func timeUntilNextChange(at now: Date) -> TimeInterval {
    let offset = offset(at: now)
    let fraction = offset - offset.rounded(.down)
    return fraction > 0 ? fraction : 1
  }

  static func format(seconds: Int) -> String {
    String(format: "%02d:%02d", seconds / 60, seconds % 60)
  }
}

/// 编辑模式下的 4 位数字输入（MMSS），未输入的位补 0。
struct DigitInput: Equatable {
  static let length = 4

  private(set) var digits: [Int] = []

  /// 返回是否接受该数字。秒的十位只能是 0–5。
  @discardableResult
  mutating func append(_ digit: Int) -> Bool {
    guard (0...9).contains(digit), digits.count < Self.length else { return false }
    if digits.count == 2, digit > 5 { return false }
    digits.append(digit)
    return true
  }

  mutating func deleteLast() {
    _ = digits.popLast()
  }

  var seconds: Int {
    let padded = digits + Array(repeating: 0, count: Self.length - digits.count)
    return (padded[0] * 10 + padded[1]) * 60 + padded[2] * 10 + padded[3]
  }
}
