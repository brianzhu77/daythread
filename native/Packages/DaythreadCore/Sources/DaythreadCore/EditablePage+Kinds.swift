/// A line's kind set in place, and the `/` list's pick (design §19.5), as the web's editor does them: the Aa menu's
/// `updateBlock`, BlockNote's slash menu (`clearQuery`, `insertOrUpdateBlockForSlashMenu`, `insertSeparator`).
extension EditablePage {
  /// A line's kind changed in place (the shortcut, `/` and Aa, §19.5): its id, words and nested lines kept, its colours
  /// and alignment kept where the new kind has them, `taskId` `editor-task:<id>` and the page's role and plan date for a
  /// to-do. Nil, the page unchanged, when refused: the page unreadable, the block not a line of the page, a to-do (D90),
  /// the kind it has (a heading by level, a numbered line whatever its start), `.divider`, or a heading where
  /// `canHoldHeading` fails (the line has a parent or nested lines, D94).
  @discardableResult
  public mutating func setKind(_ kind: NewBlock.Kind, of block: String) -> Block? {
    guard canSetKind(kind, of: block), let path = editablePath(of: block) else { return nil }
    changeKind(at: path, to: kind)
    markChanged()
    return self[path]
  }

  /// Whether `setKind(kind, of: block)` would change the page; `setKind` asks it first, so the two cannot differ.
  public func canSetKind(_ kind: NewBlock.Kind, of block: String) -> Bool {
    guard isReadable, let path = editablePath(of: block) else { return false }
    let line = self[path]
    guard line.type != "task", kind != .divider, !Self.holds(kind, line) else { return false }
    if case .heading = kind { return canHoldHeading(at: path) }
    return true
  }

  /// How the `/` list was opened: by a typed `/` (the range starts at it) or by the bar's `+` (Ruling 1: the range
  /// is the query alone, empty at first).
  public enum SlashOpener: Sendable { case typed, button }

  /// Whether picking `kind` from the `/` list in `block` is allowed once `range` (the `/` and the query, or with
  /// `.button` the query alone, which may be empty) is removed: false for a to-do, a range outside the words, a typed
  /// range that does not start at a `/`, and a heading that would have a parent or nested lines (replacing: the
  /// line's; inserting: the line's parent).
  public func canPick(
    _ kind: NewBlock.Kind, in block: String, removing range: Range<Int>, opener: SlashOpener = .typed
  ) -> Bool {
    guard isReadable, let path = editablePath(of: block) else { return false }
    let line = self[path]
    guard line.type != "task", let rest = Self.removing(range, from: line, opener: opener) else { return false }
    guard case .heading = kind else { return true }
    if !rest.isEmpty { return path.count == 1 }
    // The same heading stays as it is: the pick only removes the query.
    return Self.holds(kind, line) || canHoldHeading(at: path)
  }

  /// A `/` item picked (BlockNote's `clearQuery`, then `insertOrUpdateBlockForSlashMenu` or `insertSeparator`): `range`
  /// removed from the line; then, when the line holds no words, it becomes `kind` (the same kind: nothing more),
  /// otherwise a new empty line of `kind` goes right after it, as its next sibling; a divider replaces an empty line
  /// keeping its nested lines, or goes after a line with words, and the caret goes to the next line when that is an
  /// empty paragraph with nothing nested, else to a new paragraph after the divider. Returns the caret (offset 0 of the
  /// line changed or made); nil, the page unchanged, when `canPick` says no.
  public mutating func pick(
    _ kind: NewBlock.Kind, in block: String, removing range: Range<Int>, opener: SlashOpener = .typed
  ) -> Caret? {
    guard canPick(kind, in: block, removing: range, opener: opener), let path = editablePath(of: block),
      let rest = Self.removing(range, from: self[path], opener: opener)
    else { return nil }
    self[path].content = rest.json
    markChanged()
    let line = self[path]
    let emptied = rest.isEmpty

    if kind == .divider { return makeDivider(of: line, at: path, replacing: emptied) }
    if emptied {
      if !Self.holds(kind, line) { changeKind(at: path, to: kind) }
      return Caret(block: block, offset: 0)
    }
    let made = NewBlock.make(kind, id: makeID(), content: .array([]), pageDate: pageDate)
    modifySiblings(of: path) { list, index in list.insert(made, at: index + 1) }
    return Caret(block: made.id, offset: 0)
  }

  /// The web's Aa rule: a heading only at the top level, with no lines under it.
  func canHoldHeading(at path: Path) -> Bool {
    path.count == 1 && self[path].children.isEmpty
  }

  /// The kind change itself, unchecked (the typed shortcut keeps the web's input rule, which does not check).
  mutating func changeKind(at path: Path, to kind: NewBlock.Kind) {
    var line = self[path]
    let made = NewBlock.make(kind, id: line.id, content: nil, pageDate: pageDate)
    line.type = made.type
    // The type change keeps the colours and alignment the line had, for a kind that has them.
    var props = made.props
    for key in ["backgroundColor", "textColor", "textAlignment"] where props[key] != nil {
      if let value = line.props[key] { props[key] = value }
    }
    line.props = props
    self[path] = line
  }

  /// The line's words with `range` taken out, or nil when the range is not inside them or, typed, does not start at
  /// a `/`. The bar's `+` typed no `/`, so its range is the query alone and may be empty.
  private static func removing(_ range: Range<Int>, from line: Block, opener: SlashOpener) -> InlineContent? {
    var words = InlineContent(line.content)
    let units = Array(words.plain.utf16)
    guard range.lowerBound >= 0, range.upperBound <= units.count else { return nil }
    switch opener {
    case .typed: guard !range.isEmpty, units[range.lowerBound] == 0x2F else { return nil }
    case .button: break
    }
    words.replace(range, with: "")
    return words
  }

  /// Whether the line already is `kind`: a heading by level, a numbered line whatever its start.
  private static func holds(_ kind: NewBlock.Kind, _ line: Block) -> Bool {
    switch kind {
    case .paragraph: line.type == "paragraph"
    case .bullet: line.type == "bulletListItem"
    case .numbered: line.type == "numberedListItem"
    case .quote: line.type == "quote"
    case .divider: line.type == "divider"
    case .todo: line.type == "task"
    case .heading(let level): line.type == "heading" && line.props["level"]?.intValue == level
    }
  }
}
