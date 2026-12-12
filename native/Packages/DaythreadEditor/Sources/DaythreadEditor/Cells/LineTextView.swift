#if canImport(UIKit)
  import DaythreadCore
  import UIKit

  /// What the screen is told about a line beyond what `UITextViewDelegate` says.
  @MainActor
  protocol LineTextViewDelegate: UITextViewDelegate {
    /// A key that changes the page's structure: Return, Backspace at the start of the line, Tab or Shift-Tab, never
    /// while text is marked. True when the screen took it; a Backspace it did not take deletes as usual.
    func lineTextView(_ line: LineTextView, didPress key: EditablePage.Key) -> Bool
    /// Marked text was set or committed, which a text view does not always report as a change of its text.
    func lineTextViewMarkedTextDidChange(_ line: LineTextView)
    /// The line has given the keyboard up: its resign is over.
    func lineTextViewDidGiveUpKeyboard(_ line: LineTextView)
    /// The line's resign was refused: it keeps the keyboard, though its resign may have ended a composition.
    func lineTextViewKeptKeyboard(_ line: LineTextView)
    /// Whether some row in that direction takes a caret.
    func lineTextView(_ line: LineTextView, canMoveCaret direction: LineTextView.Direction) -> Bool
    /// The caret goes to the next row in that direction that takes one, as near to `point` (in the line's
    /// coordinates) across the row as its words allow.
    func lineTextView(_ line: LineTextView, moveCaret direction: LineTextView.Direction, near point: CGPoint)
    /// Whether the line's row has actions for ⌘/ to open.
    func lineTextViewHasRowMenu(_ line: LineTextView) -> Bool
    /// ⌘/: the row's actions, at the caret.
    func lineTextViewShowRowMenu(_ line: LineTextView)
    /// VoiceOver's action for a day the line's chips name.
    func lineTextView(_ line: LineTextView, asksForDay date: LocalDate)
    /// Whether a list is open at this line's caret: ↑ and ↓ go to it (nothing marked), and Escape is a key.
    func lineTextViewListIsOpen(_ line: LineTextView) -> Bool
    /// ↑ or ↓ with the list open and nothing marked.
    func lineTextView(_ line: LineTextView, movesList direction: LineTextView.Direction)
    /// Escape with the list open and nothing marked: it closes, the text kept.
    func lineTextViewClosesList(_ line: LineTextView)
    /// VoiceOver's actions for the list open at this line's caret: one per row that can be picked, in order; none when
    /// no list shows rows here.
    func lineTextViewListActions(_ line: LineTextView) -> [UIAccessibilityCustomAction]
    /// A text style toggled over the line's selection (D89): a key, the edit menu or the Mac's Format menu.
    func lineTextView(_ line: LineTextView, toggles style: InlineStyle)
    /// Whether a line style's key or item is taken here: true where the page would set it, and for the line's own style,
    /// which then does nothing (Ruling 4).
    func lineTextView(_ line: LineTextView, canSet style: LineStyle) -> Bool
    /// A line style's key or item: the line's kind set by the page's rules.
    func lineTextView(_ line: LineTextView, sets style: LineStyle)
    /// The line's own style, checked in a menu; nil for a line that has none.
    func lineTextViewStyle(_ line: LineTextView) -> LineStyle?
    /// The view above the keyboard while the line has it: the phone's formatting bar, or nil.
    func lineTextViewAccessory(_ line: LineTextView) -> UIView?
  }

  /// A row's words: a text view on TextKit 2 that does not scroll and adds no inset of its own, so the row's margins
  /// are the only space around the words.
  final class LineTextView: UITextView {
    /// The row whose words these are. Set on every configure, so a reused cell never speaks for an old row.
    var rowID: String?
    /// The words as read aloud (`InlineAttributedText.spoken`): the line's text, with each token's words where its
    /// attachment is, a date chip's label when it has a face.
    var words = ""
    /// The line's text as the page last had it when the two were the same: when the line was drawn, and after each
    /// read. A change on screen is read against it, and only into a page line that still holds it.
    var syncedText = ""
    /// The traits a heading adds to the text view's own.
    var addedTraits: UIAccessibilityTraits = []

    private var lineDelegate: LineTextViewDelegate? { delegate as? LineTextViewDelegate }

    init() {
      super.init(frame: .zero, textContainer: nil)
      isScrollEnabled = false
      textContainerInset = .zero
      textContainer.lineFragmentPadding = 0
      // Lines spaced as a label spaces them: the row's label lays the words out (`LineBlockCell`), and with the font's
      // leading TextKit 2 puts more space between lines than the label does, so the words would outgrow the row.
      textLayoutManager?.usesFontLeading = false
      backgroundColor = .clear
      // Styles come from the line's runs; pasting brings in words, never their look.
      allowsEditingTextAttributes = false
      // Three hyphens typed in a row are the divider shortcut; turned into a dash as they are typed, the line would
      // never read "---". Autocorrection, spelling, smart quotes and dictation stay the system's.
      smartDashesType = .no
      isAccessibilityElement = true
      textDragDelegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var accessibilityValue: String? {
      get { words }
      set {}
    }

    /// The screen's bar (§19.7): one toolbar shared by every line, asked for each time the keyboard comes to a line.
    override var inputAccessoryView: UIView? {
      get { lineDelegate?.lineTextViewAccessory(self) }
      set {}
    }

    /// The days the line's chips name, in order, each once, the page's own day left out
    /// (`InlineAttributedText.chipDays`); set by the cell when they change (never on a keystroke that changes none).
    /// Its VoiceOver actions are made from it.
    var chipDays: [ChipFace] = [] {
      didSet { makeChipActions() }
    }

    /// How many times the chip actions were made (tests read it).
    private(set) var chipActionsMade = 0
    private var chipActions: [UIAccessibilityCustomAction] = []
    /// What was set from outside: a to-do's row actions.
    private var rowActions: [UIAccessibilityCustomAction]?

    /// One action per day, named for it (Ruling 2), after the row's own; it asks for the day and answers true.
    private func makeChipActions() {
      chipActionsMade += 1
      chipActions = chipDays.map { face in
        UIAccessibilityCustomAction(name: face.dayName) { [weak self] _ in
          guard let self else { return false }
          lineDelegate?.lineTextView(self, asksForDay: face.date)
          return true
        }
      }
    }

    /// The open list's rows first (what he just asked for, R18), then what was set (a to-do's row actions), then one
    /// action per day the line's chips name. The list's are made only when asked, which a keystroke never does.
    override var accessibilityCustomActions: [UIAccessibilityCustomAction]? {
      get {
        let listed = lineDelegate?.lineTextViewListActions(self) ?? []
        let own = chipActions.isEmpty ? rowActions : (rowActions ?? []) + chipActions
        return listed.isEmpty ? own : listed + (own ?? [])
      }
      set { rowActions = newValue }
    }

    /// The text view's own traits, which say whether it is edited, with a heading's added.
    override var accessibilityTraits: UIAccessibilityTraits {
      get { super.accessibilityTraits.union(addedTraits) }
      set { super.accessibilityTraits = newValue }
    }

    /// Sets what the line shows, keeping the caret and the selection where they were in the words, clamped to them.
    func show(_ text: NSAttributedString) {
      let selection = selectedRange
      attributedText = text
      syncedText = text.string
      guard isFirstResponder else { return }
      let length = (self.text as NSString).length
      let location = min(selection.location, length)
      selectedRange = NSRange(location: location, length: min(selection.length, length - location))
    }

    // MARK: words that come in

    /// What stands in the text for a token's attachment. It is never a character of the line.
    static let objectReplacement = Unicode.Scalar(0xFFFC)!

    /// Return, as a keyboard may spell it.
    static func isReturn(_ text: String) -> Bool { text == "\n" || text == "\r" || text == "\r\n" }

    // Checked scalar by scalar: a tab or an object replacement followed by a combining mark is one Character, which
    // equals neither.

    /// Whether words that come in hold something a line never holds: a line break, a tab, an object replacement.
    static func needsCleaning(_ text: String) -> Bool {
      text.unicodeScalars.contains { isBreak($0) || $0 == objectReplacement }
    }

    static func holdsObjectReplacement(_ text: String) -> Bool {
      text.unicodeScalars.contains(objectReplacement)
    }

    /// The words as one line: each line break (CR LF as one) and tab a space, and no object replacement character.
    static func cleaned(_ text: String) -> String {
      var words = String.UnicodeScalarView()
      var previous: Unicode.Scalar?
      for scalar in text.unicodeScalars {
        defer { previous = scalar }
        if scalar == objectReplacement || (scalar == "\n" && previous == "\r") { continue }
        words.append(isBreak(scalar) ? " " : scalar)
      }
      return String(words)
    }

    private static func isBreak(_ scalar: Unicode.Scalar) -> Bool {
      scalar == "\t" || CharacterSet.newlines.contains(scalar)
    }

    /// Replaces `range` with `words` on the run loop's next turn, as typing would: a text view ignores a change made
    /// while it asks its delegate about another. Dropped if the line is given to another row, its text changes, or it
    /// stops being editable before then: the range belongs to the text as it is now. In the common modes, so it does
    /// not wait for a scroll of the list to end.
    func replaceSoon(_ range: NSRange, with words: String) {
      cancelPendingReplacement()
      pendingReplacement = (range, words, rowID, text)
      perform(#selector(replacePending), with: nil, afterDelay: 0, inModes: [.common])
    }

    func cancelPendingReplacement() {
      pendingReplacement = nil
      NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(replacePending), object: nil)
    }

    private var pendingReplacement: (range: NSRange, words: String, rowID: String?, text: String)?

    /// What is waiting for the run loop's next turn goes in now: a key that comes first acts after the words.
    func applyPendingReplacement() {
      guard pendingReplacement != nil else { return }
      NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(replacePending), object: nil)
      replacePending()
    }

    @objc private func replacePending() {
      guard let pending = pendingReplacement else { return }
      pendingReplacement = nil
      guard
        isEditable, pending.rowID == rowID, pending.text == text,
        let start = position(from: beginningOfDocument, offset: pending.range.location),
        let end = position(from: start, offset: pending.range.length),
        let replaced = textRange(from: start, to: end)
      else { return }
      whilePasting { replace(replaced, withText: pending.words) }
      // The caret goes after the words, as it does after typing them.
      selectedRange = NSRange(location: pending.range.location + (pending.words as NSString).length, length: 0)
    }

    /// Return is a key of the page's, not a character of the line; while text is marked it only commits it. A tab is
    /// the Tab key (an iPad's software keyboard sends it as a character). Other line breaks and tabs become spaces,
    /// and an object replacement character is dropped. (A keyboard asks the delegate first; this holds for every
    /// other caller too.)
    override func insertText(_ text: String) {
      if Self.isReturn(text) {
        if markedTextRange != nil {
          unmarkText()
        } else {
          _ = lineDelegate?.lineTextView(self, didPress: .returnKey)
        }
        return
      }
      if text == "\t" {
        if markedTextRange == nil { _ = lineDelegate?.lineTextView(self, didPress: .tab) }
        return
      }
      guard Self.needsCleaning(text) else {
        super.insertText(text)
        return
      }
      let words = Self.cleaned(text)
      if !words.isEmpty { super.insertText(words) }
    }

    override func replace(_ range: UITextRange, withText text: String) {
      super.replace(range, withText: Self.needsCleaning(text) ? Self.cleaned(text) : text)
    }

    /// Pasted words go in as one line, without object replacement characters.
    override func paste(_ sender: Any?) {
      whilePasting {
        guard let words = UIPasteboard.general.string, Self.needsCleaning(words) else {
          super.paste(sender)
          return
        }
        let cleaned = Self.cleaned(words)
        if !cleaned.isEmpty { insertText(cleaned) }
      }
    }

    /// True while words come in by a paste or a drop's cleaning: no list opens from them (Correction 5).
    private(set) var changeIsPasted = false

    /// Runs `body` with `changeIsPasted` set.
    func whilePasting(_ body: () -> Void) {
      let was = changeIsPasted
      changeIsPasted = true
      body()
      changeIsPasted = was
    }

    /// A chip goes to the pasteboard as its words: its attachment's character is not words.
    override func copy(_ sender: Any?) {
      guard selectedRange.length > 0, holdsToken(in: selectedRange) else {
        super.copy(sender)
        return
      }
      UIPasteboard.general.string = pasteboardWords(in: selectedRange)
    }

    override func cut(_ sender: Any?) {
      guard isEditable, selectedRange.length > 0, holdsToken(in: selectedRange), let range = selectedTextRange else {
        super.cut(sender)
        return
      }
      UIPasteboard.general.string = pasteboardWords(in: selectedRange)
      replace(range, withText: "")
    }

    /// The words in `range` as they read: each token's words where its attachment is. Each attachment character is
    /// one token, so two the same side by side are two; a character that is not an attachment is itself.
    func pasteboardWords(in range: NSRange) -> String {
      let text = attributedText.attributedSubstring(from: range)
      var out = ""
      text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { attributes, part, _ in
        if attributes[.attachment] != nil, let words = attributes[InlineTextStorage.tokenWords] as? String {
          out += String(repeating: words, count: part.length)
        } else {
          out += text.attributedSubstring(from: part).string
        }
      }
      return out
    }

    private func holdsToken(in range: NSRange) -> Bool {
      var found = false
      attributedText.enumerateAttribute(.attachment, in: range) { value, _, stop in
        if value != nil {
          found = true
          stop.pointee = true
        }
      }
      return found
    }

    // MARK: marked text and keys

    /// True while marked text is set or committed: the text view may report that as a change of its text as well, and
    /// the line reports it after (`lineTextViewMarkedTextDidChange`), so a listener told once per change can tell.
    private(set) var isMarkingText = false

    // The flag is put back to what it was before the line reports, not after: the report is the one a listener takes,
    // and an `unmarkText` called from inside `super.setMarkedText` must leave it set for the rest of the outer call.

    override func setMarkedText(_ markedText: String?, selectedRange: NSRange) {
      let was = isMarkingText
      isMarkingText = true
      super.setMarkedText(markedText, selectedRange: selectedRange)
      isMarkingText = was
      lineDelegate?.lineTextViewMarkedTextDidChange(self)
    }

    override func unmarkText() {
      let was = isMarkingText
      isMarkingText = true
      super.unmarkText()
      isMarkingText = was
      lineDelegate?.lineTextViewMarkedTextDidChange(self)
    }

    /// A composition ends with the keyboard. The system commits it without calling `unmarkText` or reporting a change
    /// of the text (seen on the simulator), so the line would stay composing; it is committed here, and read.
    @discardableResult
    override func resignFirstResponder() -> Bool {
      isGivingUpKeyboard = true
      if markedTextRange != nil { unmarkText() }
      let resigned = super.resignFirstResponder()
      isGivingUpKeyboard = false
      if resigned {
        lineDelegate?.lineTextViewDidGiveUpKeyboard(self)
      } else {
        lineDelegate?.lineTextViewKeptKeyboard(self)
      }
      return resigned
    }

    /// True while the line's resign is under way: what it commits then must not take the keyboard back.
    private(set) var isGivingUpKeyboard = false

    /// True while its cell gives the line to another row, or to none (`LineBlockCell.releaseLine`): the list is
    /// dequeuing or configuring the cell, and must not be given a snapshot from inside that.
    var isBeingReleased = false

    override func deleteBackward() {
      let atStart = markedTextRange == nil && selectedRange == NSRange(location: 0, length: 0)
      if atStart, lineDelegate?.lineTextView(self, didPress: .backspace) == true { return }
      super.deleteBackward()
    }

    override var keyCommands: [UIKeyCommand]? {
      let tab = UIKeyCommand(input: "\t", modifierFlags: [], action: #selector(pressTab))
      let shiftTab = UIKeyCommand(input: "\t", modifierFlags: .shift, action: #selector(pressShiftTab))
      let up = UIKeyCommand(input: UIKeyCommand.inputUpArrow, modifierFlags: [], action: #selector(caretToRowAbove))
      let down = UIKeyCommand(input: UIKeyCommand.inputDownArrow, modifierFlags: [], action: #selector(caretToRowBelow))
      // Without priority the text view would type a tab character into the line, and move the caret itself on the
      // arrows. The arrows are taken only on the line's edge, or for the open list at the caret (`canPerformAction`);
      // elsewhere they are the system's.
      // ⌘/ opens the row's actions, as on the web; only on a row that has them (`canPerformAction`).
      // No discoverability title: the app shows no words of its own the web does not.
      let menu = UIKeyCommand(input: "/", modifierFlags: .command, action: #selector(showRowMenu))
      var commands = [tab, shiftTab, up, down, menu]
      // Escape is a key only while a list at the caret takes keys; otherwise it stays the system's. While he composes it
      // is not offered at all: the input method's (`listTakesKeys`).
      if listTakesKeys {
        commands.append(UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(closeList)))
      }
      // On the Mac the Format menu's items carry these keys, so none is bound twice (Ruling 15).
      #if !targetEnvironment(macCatalyst)
        commands += styleKeyCommands
      #endif
      for command in commands { command.wantsPriorityOverSystemBehavior = true }
      return (super.keyCommands ?? []) + commands
    }

    /// The style keys the line binds itself: strike, code and the eight block keys (`StyleKeys`). Made once: the
    /// system asks for `keyCommands` at every key.
    private lazy var styleKeyCommands: [UIKeyCommand] = {
      let toggles = InlineStyle.allCases.filter(StyleKeys.lineBindsKey).map { style in
        let key = StyleKeys.key(style)
        return UIKeyCommand(input: key.input, modifierFlags: key.modifiers, action: StyleKeys.action(style))
      }
      let kinds = LineStyle.allCases.map { style in
        let key = StyleKeys.key(style)
        return UIKeyCommand(
          action: StyleKeys.setLineStyle, input: key.input, modifierFlags: key.modifiers, propertyList: style.rawValue)
      }
      return toggles + kinds
    }()

    // MARK: styles

    /// Bold, italic and underline are the system's actions (⌘B, ⌘I, ⌘U, the edit menu's Format, the Mac's menu); they
    /// go through the page, which the text view's own attributes never reach (D89).
    override func toggleBoldface(_ sender: Any?) { lineDelegate?.lineTextView(self, toggles: .bold) }

    override func toggleItalics(_ sender: Any?) { lineDelegate?.lineTextView(self, toggles: .italic) }

    override func toggleUnderline(_ sender: Any?) { lineDelegate?.lineTextView(self, toggles: .underline) }

    @objc func toggleStrike(_ sender: Any?) { lineDelegate?.lineTextView(self, toggles: .strike) }

    @objc func toggleCode(_ sender: Any?) { lineDelegate?.lineTextView(self, toggles: .code) }

    /// A line style's key or menu item; the command's `propertyList` is the style's `rawValue`.
    @objc func setLineStyle(_ sender: UICommand) {
      guard let style = Self.lineStyle(of: sender) else { return }
      lineDelegate?.lineTextView(self, sets: style)
    }

    /// The line's own style is checked in a menu (Aa's rule, Ruling 4).
    override func validate(_ command: UICommand) {
      super.validate(command)
      guard command.action == StyleKeys.setLineStyle, let style = Self.lineStyle(of: command) else { return }
      command.state = lineDelegate?.lineTextViewStyle(self) == style ? .on : .off
    }

    private static func lineStyle(of sender: Any?) -> LineStyle? {
      ((sender as? UICommand)?.propertyList as? String).flatMap(LineStyle.init(rawValue:))
    }

    /// A text style is offered over a selection of an editable line with nothing marked: at an empty caret it does
    /// nothing (D89), and while he composes the key is the input method's.
    private var takesTextStyle: Bool {
      isEditable && markedTextRange == nil && selectedRange.length > 0
    }

    /// Up or down out of a row.
    enum Direction { case up, down }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
      switch action {
      case #selector(caretToRowAbove): listTakesKeys || leavesRow(.up)
      case #selector(caretToRowBelow): listTakesKeys || leavesRow(.down)
      case #selector(closeList): listTakesKeys
      // Not while composing: the key would interrupt the input method's words.
      case #selector(showRowMenu): markedTextRange == nil && lineDelegate?.lineTextViewHasRowMenu(self) == true
      // Although `allowsEditingTextAttributes` stays false: the page holds the styles, not the text view.
      case #selector(toggleBoldface(_:)), #selector(toggleItalics(_:)), #selector(toggleUnderline(_:)),
        #selector(toggleStrike(_:)), #selector(toggleCode(_:)):
        takesTextStyle
      case StyleKeys.setLineStyle:
        isEditable && markedTextRange == nil
          && Self.lineStyle(of: sender).map { lineDelegate?.lineTextView(self, canSet: $0) == true } == true
      default: super.canPerformAction(action, withSender: sender)
      }
    }

    /// Whether an arrow key takes the caret out of the row: the caret, with nothing selected or marked, is on the
    /// row's first visual line (up) or last (down), and some row that way takes a caret.
    private func leavesRow(_ direction: Direction) -> Bool {
      guard markedTextRange == nil, let caret = selectedTextRange, caret.isEmpty else { return false }
      let edge = caretRect(for: direction == .up ? beginningOfDocument : endOfDocument)
      let here = caretRect(for: caret.start)
      guard abs(here.midY - edge.midY) < max(1, edge.height / 2) else { return false }
      return lineDelegate?.lineTextView(self, canMoveCaret: direction) ?? false
    }

    @objc private func showRowMenu() {
      guard markedTextRange == nil else { return }
      lineDelegate?.lineTextViewShowRowMenu(self)
    }

    /// Whether the open list at the caret takes ↑, ↓ and Escape: never while text is marked, when they are the input
    /// method's. The delegate's Bool is asked first: cheap, and usually false, before the text view's marked range
    /// (Ruling 16).
    private var listTakesKeys: Bool {
      lineDelegate?.lineTextViewListIsOpen(self) == true && markedTextRange == nil
    }

    @objc private func caretToRowAbove() { arrow(.up) }

    @objc private func caretToRowBelow() { arrow(.down) }

    /// An arrow moves the open list's highlight, or else the caret out of the row.
    private func arrow(_ direction: Direction) {
      if listTakesKeys {
        lineDelegate?.lineTextView(self, movesList: direction)
      } else {
        moveCaret(direction)
      }
    }

    @objc private func closeList() {
      guard listTakesKeys else { return }
      lineDelegate?.lineTextViewClosesList(self)
    }

    private func moveCaret(_ direction: Direction) {
      guard leavesRow(direction), let caret = selectedTextRange else { return }
      let here = caretRect(for: caret.start)
      lineDelegate?.lineTextView(self, moveCaret: direction, near: CGPoint(x: here.midX, y: here.midY))
    }

    @objc private func pressTab() {
      guard markedTextRange == nil else { return }
      _ = lineDelegate?.lineTextView(self, didPress: .tab)
    }

    @objc private func pressShiftTab() {
      guard markedTextRange == nil else { return }
      _ = lineDelegate?.lineTextView(self, didPress: .shiftTab)
    }
  }

  extension LineTextView: UITextDragDelegate {
    /// A date chip's pill lifts nothing of its own: a pill that travels alone and flies back does nothing he wants, and
    /// a drop of it would bypass what pasting cleans (Task 7, fix 1). Measured: the long press is then the row's.
    func textDraggableView(_ textDraggableView: UIView & UITextDraggable, itemsForDrag dragRequest: UITextDragRequest)
      -> [UIDragItem]
    {
      let start = offset(from: beginningOfDocument, to: dragRequest.dragRange.start)
      let end = offset(from: beginningOfDocument, to: dragRequest.dragRange.end)
      return dragItems(
        at: NSRange(location: start, length: end - start), suggested: dragRequest.suggestedItems,
        selected: dragRequest.isSelected)
    }

    /// The items a drag that begins on `range` carries: his selection holding a token carries its stored words as plain
    /// text, what copy carries (the system's items carry the attachment, whose character a drop cleans away, so the
    /// chip's words would be lost); a drag that is not his selection and holds a date chip carries nothing; anything
    /// else what the system suggests (a page reference's token, words, a selection of words).
    func dragItems(at range: NSRange, suggested: [UIDragItem], selected: Bool) -> [UIDragItem] {
      guard range.length > 0, NSMaxRange(range) <= textStorage.length else { return suggested }
      if selected {
        guard holdsToken(in: range) else { return suggested }
        return [UIDragItem(itemProvider: NSItemProvider(object: pasteboardWords(in: range) as NSString))]
      }
      var holdsAChip = false
      textStorage.enumerateAttribute(InlineTextStorage.chipDate, in: range) { value, _, stop in
        if value != nil {
          holdsAChip = true
          stop.pointee = true
        }
      }
      return holdsAChip ? [] : suggested
    }
  }
#endif
