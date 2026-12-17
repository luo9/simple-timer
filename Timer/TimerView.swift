import AppKit

/// 悬浮窗内容：显示时间文本，处理双击编辑、右键暂停和键盘输入。
/// 不持有计时状态，只通过回调把用户意图交给控制器。
@MainActor
final class TimerView: NSView {
  static let font = NSFont.monospacedSystemFont(ofSize: 29, weight: .bold)

  static let preferredSize: NSSize = {
    let size = ("00:00" as NSString).size(withAttributes: [.font: font])
    return NSSize(width: ceil(size.width) + 20, height: ceil(size.height) + 10)
  }()

  /// 编辑确认，参数为输入的秒数（> 0）
  var onCommit: ((Int) -> Void)?
  var onTogglePause: (() -> Void)?

  private let label = NSTextField(labelWithString: "00:00")
  private var displayed = (text: "00:00", color: NSColor.systemRed)
  /// 非 nil 表示处于编辑模式
  private var input: DigitInput?

  var isEditing: Bool { input != nil }

  override var acceptsFirstResponder: Bool { true }

  init() {
    super.init(frame: NSRect(origin: .zero, size: Self.preferredSize))
    wantsLayer = true
    layer?.backgroundColor = NSColor.white.cgColor
    layer?.cornerRadius = 10

    label.font = Self.font
    label.alignment = .center
    label.translatesAutoresizingMaskIntoConstraints = false
    addSubview(label)
    NSLayoutConstraint.activate([
      label.leadingAnchor.constraint(equalTo: leadingAnchor),
      label.trailingAnchor.constraint(equalTo: trailingAnchor),
      label.centerYAnchor.constraint(equalTo: centerYAnchor)
    ])
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) is not supported")
  }

  func show(_ text: String, color: NSColor) {
    displayed = (text, color)
    guard !isEditing else { return }
    label.stringValue = text
    label.textColor = color
  }

  // MARK: - Mouse

  /// 点击统一落在本视图上（label 不拦截），同时保留背景拖动窗口。
  override func hitTest(_ point: NSPoint) -> NSView? {
    frame.contains(point) ? self : nil
  }

  override func mouseUp(with event: NSEvent) {
    if event.clickCount == 2 { beginEditing() }
  }

  override func rightMouseUp(with _: NSEvent) {
    onTogglePause?()
  }

  // MARK: - Editing

  func beginEditing() {
    input = DigitInput()
    renderInput()
    NSApp.activate()
    window?.makeKeyAndOrderFront(nil)
    window?.makeFirstResponder(self)
  }

  func endEditing(commit: Bool) {
    guard let input else { return }
    self.input = nil
    window?.makeFirstResponder(nil)
    show(displayed.text, color: displayed.color)
    if commit, input.seconds > 0 {
      onCommit?(input.seconds)
    }
  }

  override func keyDown(with event: NSEvent) {
    guard var input else {
      super.keyDown(with: event)
      return
    }
    switch event.keyCode {
    case 36, 76:  // Return, keypad Enter
      endEditing(commit: true)

    case 53:  // Escape
      endEditing(commit: false)

    case 51, 117:  // Delete, forward delete
      input.deleteLast()
      self.input = input
      renderInput()

    default:
      guard let chars = event.characters, chars.count == 1, let digit = Int(chars) else { return }
      if input.append(digit) {
        self.input = input
        renderInput()
      }
    }
  }

  /// 已输入位为黑色，当前位为蓝色 `_`，其余位为灰色 `0`。
  private func renderInput() {
    guard let input else { return }
    let gray = NSColor(white: 0.75, alpha: 1)
    let text = NSMutableAttributedString()
    func append(_ string: String, _ color: NSColor) {
      text.append(NSAttributedString(string: string, attributes: [.font: Self.font, .foregroundColor: color]))
    }
    for index in 0..<DigitInput.length {
      if index == 2 { append(":", gray) }
      if index < input.digits.count {
        append(String(input.digits[index]), .black)
      } else if index == input.digits.count {
        append("_", .systemBlue)
      } else {
        append("0", gray)
      }
    }
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    text.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: text.length))
    label.attributedStringValue = text
  }
}
