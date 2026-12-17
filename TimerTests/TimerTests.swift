@testable import Timer
import XCTest

final class TimerModelTests: XCTestCase {
  private let start = Date(timeIntervalSinceReferenceDate: 1_000)

  private func at(_ seconds: TimeInterval) -> Date {
    start.addingTimeInterval(seconds)
  }

  // MARK: - Idle

  func testIdleShowsZero() {
    let model = TimerModel()
    XCTAssertTrue(model.isIdle)
    XCTAssertEqual(model.displaySeconds(at: start), 0)
    XCTAssertEqual(model.phase(at: start), .idle)
  }

  func testTogglePauseOnIdleDoesNothing() {
    var model = TimerModel()
    model.togglePause(now: start)
    XCTAssertTrue(model.isIdle)
  }

  // MARK: - Countdown

  func testCountdownShowsFullDurationAtStart() {
    var model = TimerModel()
    model.startCountdown(seconds: 300, now: start)
    XCTAssertEqual(model.displaySeconds(at: start), 300)
    XCTAssertEqual(model.displaySeconds(at: at(0.4)), 300)
    XCTAssertEqual(model.displaySeconds(at: at(1)), 299)
    XCTAssertEqual(model.phase(at: start), .counting)
  }

  func testWarningPhaseInLastMinute() {
    var model = TimerModel()
    model.startCountdown(seconds: 120, now: start)
    XCTAssertEqual(model.phase(at: at(60)), .counting)  // 01:00
    XCTAssertEqual(model.phase(at: at(60.5)), .counting)  // 剩 59.5s，向上取整仍显示 01:00
    XCTAssertEqual(model.phase(at: at(61)), .warning)  // 00:59
    XCTAssertEqual(model.displaySeconds(at: at(61)), 59)
  }

  func testCountdownTurnsIntoOvertime() {
    var model = TimerModel()
    model.startCountdown(seconds: 10, now: start)
    XCTAssertEqual(model.phase(at: at(9.9)), .warning)
    XCTAssertEqual(model.displaySeconds(at: at(9.9)), 1)
    XCTAssertEqual(model.phase(at: at(10)), .overtime)
    XCTAssertEqual(model.displaySeconds(at: at(10)), 0)
    XCTAssertEqual(model.displaySeconds(at: at(10.9)), 0)
    XCTAssertEqual(model.displaySeconds(at: at(75)), 65)
  }

  // MARK: - Count up

  func testCountUpStartsFromZero() {
    var model = TimerModel()
    model.startCountUp(now: start)
    XCTAssertEqual(model.phase(at: start), .overtime)
    XCTAssertEqual(model.displaySeconds(at: start), 0)
    XCTAssertEqual(model.displaySeconds(at: at(61.5)), 61)
  }

  // MARK: - Pause / resume / reset

  func testPauseFreezesCountdownAndResumeContinues() {
    var model = TimerModel()
    model.startCountdown(seconds: 300, now: start)
    model.togglePause(now: at(10))
    XCTAssertEqual(model.phase(at: at(100)), .paused)
    XCTAssertEqual(model.displaySeconds(at: at(100)), 290)

    model.togglePause(now: at(100))
    XCTAssertTrue(model.isRunning)
    XCTAssertEqual(model.displaySeconds(at: at(110)), 280)
  }

  func testPauseFreezesOvertime() {
    var model = TimerModel()
    model.startCountUp(now: start)
    model.togglePause(now: at(30))
    XCTAssertEqual(model.displaySeconds(at: at(500)), 30)
    model.togglePause(now: at(500))
    XCTAssertEqual(model.phase(at: at(510)), .overtime)
    XCTAssertEqual(model.displaySeconds(at: at(510)), 40)
  }

  func testReset() {
    var model = TimerModel()
    model.startCountdown(seconds: 60, now: start)
    model.reset()
    XCTAssertTrue(model.isIdle)
    XCTAssertEqual(model.displaySeconds(at: at(5)), 0)
  }

  // MARK: - Tick scheduling

  func testTimeUntilNextChange() {
    var model = TimerModel()
    model.startCountdown(seconds: 10, now: start)
    XCTAssertEqual(model.timeUntilNextChange(at: start), 1, accuracy: 1e-9)
    XCTAssertEqual(model.timeUntilNextChange(at: at(0.25)), 0.75, accuracy: 1e-9)
    XCTAssertEqual(model.timeUntilNextChange(at: at(12.25)), 0.75, accuracy: 1e-9)
  }

  // MARK: - Format

  func testFormat() {
    XCTAssertEqual(TimerModel.format(seconds: 0), "00:00")
    XCTAssertEqual(TimerModel.format(seconds: 59), "00:59")
    XCTAssertEqual(TimerModel.format(seconds: 90), "01:30")
    XCTAssertEqual(TimerModel.format(seconds: 6_000), "100:00")
  }
}

final class DigitInputTests: XCTestCase {
  func testEmptyIsZero() {
    XCTAssertEqual(DigitInput().seconds, 0)
  }

  func testDigitsFillMinutesThenSeconds() {
    var input = DigitInput()
    input.append(0)
    input.append(5)
    XCTAssertEqual(input.seconds, 300)
    input.append(3)
    input.append(0)
    XCTAssertEqual(input.seconds, 330)
  }

  func testPartialInputPadsWithZeros() {
    var input = DigitInput()
    input.append(1)
    XCTAssertEqual(input.seconds, 600)
  }

  func testRejectsTensOfSecondsAboveFive() {
    var input = DigitInput()
    input.append(1)
    input.append(0)
    XCTAssertFalse(input.append(6))
    XCTAssertTrue(input.append(5))
    XCTAssertEqual(input.digits, [1, 0, 5])
  }

  func testRejectsFifthDigit() {
    var input = DigitInput()
    [1, 2, 3, 4].forEach { input.append($0) }
    XCTAssertFalse(input.append(5))
    XCTAssertEqual(input.seconds, 12 * 60 + 34)
  }

  func testDeleteLast() {
    var input = DigitInput()
    input.append(1)
    input.append(2)
    input.deleteLast()
    XCTAssertEqual(input.digits, [1])
    input.deleteLast()
    input.deleteLast()
    XCTAssertTrue(input.digits.isEmpty)
  }
}
