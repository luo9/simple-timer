import AppKit
import UserNotifications

/// 持有计时状态，驱动悬浮窗、菜单栏和完成通知。
@MainActor
final class TimerController: NSObject {
  private static let frameAutosaveName = "SimpleTimerWindowFrame"
  private static let presetMinutes = [5, 10, 15, 20, 25, 30]

  private var model = TimerModel()
  private var lastPhase = TimerModel.Phase.idle
  private var tickTask: Task<Void, Never>?
  private var spaceObserver: Task<Void, Never>?
  private var isWindowHiddenByUser = false

  private let timerView = TimerView()
  private let window: FloatingWindow
  private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let toggleWindowItem = NSMenuItem()
  private let pauseItem = NSMenuItem()
  private let stopItem = NSMenuItem()

  override init() {
    window = FloatingWindow(contentView: timerView)
    super.init()

    if !window.setFrameUsingName(Self.frameAutosaveName) { window.center() }
    window.setFrameAutosaveName(Self.frameAutosaveName)
    window.orderFrontRegardless()

    timerView.onCommit = { [weak self] seconds in self?.update { $0.startCountdown(seconds: seconds) } }
    timerView.onTogglePause = { [weak self] in self?.togglePause() }

    setupStatusItem()
    observeSpaceChanges()
    render()
  }

  func showWindow() {
    isWindowHiddenByUser = false
    window.orderFrontRegardless()
  }

  // MARK: - State

  private func update(_ change: (inout TimerModel) -> Void) {
    change(&model)
    render()
    scheduleTick()
  }

  /// 只在运行时保留一个 Task，在显示值即将变化的时刻唤醒。
  /// 取消后 sleep 抛错直接退出；且 render 只读取 model，多一次也无副作用。
  private func scheduleTick() {
    tickTask?.cancel()
    tickTask = nil
    guard model.isRunning else { return }
    tickTask = Task { [weak self] in
      while let delay = self?.model.timeUntilNextChange(at: .now) {
        do {
          try await Task.sleep(for: .seconds(delay + 0.01), tolerance: .milliseconds(20))
        } catch {
          return
        }
        self?.render()
      }
    }
  }

  private func render() {
    let now = Date.now
    let phase = model.phase(at: now)
    let text = TimerModel.format(seconds: model.displaySeconds(at: now))

    timerView.show(text, color: Self.color(for: phase))

    if let button = statusItem.button {
      let title = model.isIdle ? "" : " " + text
      let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
      button.attributedTitle = NSAttributedString(string: title, attributes: [.font: font])
    }

    if phase == .overtime, lastPhase == .counting || lastPhase == .warning {
      Self.postFinishedNotification()
    }
    lastPhase = phase
  }

  private static func color(for phase: TimerModel.Phase) -> NSColor {
    switch phase {
    case .idle, .overtime: .systemRed
    case .counting: .black
    case .warning: .systemOrange
    case .paused: .systemGray
    }
  }

  private static func postFinishedNotification() {
    let content = UNMutableNotificationContent()
    content.title = "倒计时结束"
    content.body = "已转为超时计时"
    content.sound = .default
    let request = UNNotificationRequest(identifier: "timer.finished", content: content, trigger: nil)
    UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
  }

  // MARK: - Menu

  private func setupStatusItem() {
    let image = NSImage(systemSymbolName: "timer", accessibilityDescription: "Timer")
    image?.isTemplate = true
    statusItem.button?.image = image

    let menu = NSMenu()
    menu.delegate = self
    menu.addItem(configure(toggleWindowItem, action: #selector(toggleWindow)))
    menu.addItem(configure(NSMenuItem(), action: #selector(startCountUp), title: "启动正向计时"))
    menu.addItem(.separator())
    menu.addItem(configure(pauseItem, action: #selector(togglePause)))
    menu.addItem(configure(stopItem, action: #selector(stop), title: "停止计时"))
    menu.addItem(.separator())
    for minutes in Self.presetMinutes {
      let item = configure(NSMenuItem(), action: #selector(selectPreset(_:)), title: "倒计时\(minutes)分钟")
      item.tag = minutes * 60
      menu.addItem(item)
    }
    menu.addItem(.separator())
    menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    statusItem.menu = menu
  }

  private func configure(_ item: NSMenuItem, action: Selector, title: String = "") -> NSMenuItem {
    item.title = title
    item.action = action
    item.target = self
    return item
  }

  @objc private func toggleWindow() {
    if window.isVisible {
      isWindowHiddenByUser = true
      timerView.endEditing(commit: false)
      window.orderOut(nil)
    } else {
      showWindow()
    }
  }

  @objc private func startCountUp() {
    update { $0.startCountUp() }
  }

  @objc private func togglePause() {
    update { $0.togglePause() }
  }

  @objc private func stop() {
    update { $0.reset() }
  }

  @objc private func selectPreset(_ sender: NSMenuItem) {
    update { $0.startCountdown(seconds: sender.tag) }
  }

  // MARK: - Spaces

  /// 切换 Space（尤其是进出全屏）后重新置顶；全屏动画约 0.5s 后可能重置层级，故再补一次。
  private func observeSpaceChanges() {
    spaceObserver = Task { [weak self] in
      let notifications = NSWorkspace.shared.notificationCenter.notifications(
        named: NSWorkspace.activeSpaceDidChangeNotification
      )
      for await _ in notifications {
        guard self?.isWindowHiddenByUser == false else { continue }
        self?.window.orderFrontRegardless()
        try? await Task.sleep(for: .milliseconds(600))
        guard self?.isWindowHiddenByUser == false else { continue }
        self?.window.orderFrontRegardless()
      }
    }
  }
}

extension TimerController: NSMenuDelegate {
  func menuNeedsUpdate(_: NSMenu) {
    toggleWindowItem.title = window.isVisible ? "隐藏计时窗口" : "显示计时窗口"
    if case .paused = model.state {
      pauseItem.title = "继续计时"
    } else {
      pauseItem.title = "暂停计时"
    }
    pauseItem.isEnabled = !model.isIdle
    stopItem.isEnabled = !model.isIdle
  }
}

/// 无边框、可拖动、置于最高层级并跨所有 Space 显示的窗口。
private final class FloatingWindow: NSWindow {
  init(contentView: NSView) {
    super.init(
      contentRect: NSRect(origin: .zero, size: contentView.frame.size),
      styleMask: .borderless,
      backing: .buffered,
      defer: false
    )
    self.contentView = contentView
    backgroundColor = .clear
    isOpaque = false
    hasShadow = true
    isMovableByWindowBackground = true
    isReleasedWhenClosed = false
    // 最高窗口层级，可覆盖全屏应用
    level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.maximumWindow)))
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
  }

  override var canBecomeKey: Bool { true }
}
