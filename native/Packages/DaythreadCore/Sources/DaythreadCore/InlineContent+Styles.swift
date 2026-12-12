/// A style toggled over a selection, as the web's editor does it: BlockNote's `toggleStyles`, which is tiptap's
/// `toggleMark` (the plan's Correction 6, Rulings 5 to 7; the cases are `fixtures/core/styles/toggle.json`).
extension InlineContent {
  /// BlockNote's `toggleStyles({ [style]: true })` over `range` (Correction 6, Rulings 5 to 7): true when a run's
  /// styles changed; false, the words untouched, for an empty range or one that changes nothing.
  ///
  /// The range is clamped to the words and widened outward to whole characters, as `replace` does. The style is on
  /// when the selected text carrying it, plus the selected text carrying code (which excludes every other style),
  /// covers all the selected text, and some of it carries the style itself (tiptap's `isMarkActive`); tokens count
  /// toward nothing. On, it is removed; else it is added to each selected run that may take it (`setMark`): a code run
  /// takes no other style, and code added clears every other style and the link. A change rewrites the whole line as
  /// the web writes it (Ruling 6).
  public mutating func toggle(_ style: InlineStyle, in range: Range<Int>) -> Bool {
    let (lower, upper) = Self.wholeCharacters(range, in: Array(plain.utf16))
    guard lower < upper else { return false }

    var pieces = Self.cut(Self.pieces(of: items, link: nil), at: [lower, upper])
    let selected = Self.selectedIndices(of: pieces, lower: lower, upper: upper)

    var selectedWidth = 0
    var matched = 0
    var excluded = 0
    for index in selected {
      guard case .text(let text, let styles) = pieces[index].body else { continue }
      let width = text.utf16.count
      selectedWidth += width
      if Self.has(style, in: styles) {
        matched += width
      } else if style != .code, Self.has(.code, in: styles) {
        excluded += width
      }
    }
    // Ruling 5: a selection holding no text (only tokens) changes nothing.
    guard selectedWidth > 0 else { return false }
    let isOn = matched > 0 && matched + excluded >= selectedWidth

    var changed = false
    for index in selected {
      let next = isOn ? Self.removing(style, from: pieces[index]) : Self.adding(style, to: pieces[index])
      if next != pieces[index] {
        pieces[index] = next
        changed = true
      }
    }
    // Ruling 5: a toggle that changes no run's styles keeps the stored words as they were.
    guard changed else { return false }
    self = InlineContent(items: Self.written(pieces))
    return true
  }
}

// MARK: - The words as pieces

extension InlineContent {
  /// A text run or a token, with the link it sits in. `styles` is in the order the web writes (`orderedStyles`);
  /// `link` is the link's object as read, its `content` rewritten on writing.
  fileprivate struct Piece: Equatable {
    enum Body: Equatable {
      case text(String, styles: JSONObject)
      case token(JSONValue)
    }

    var body: Body
    var link: JSONObject?

    var width: Int {
      switch body {
      case .text(let text, _): text.utf16.count
      case .token: 1
      }
    }
  }

  /// BlockNote's schema order of the styles; any other key follows in the order it was read (Ruling 6).
  private static let styleOrder = ["bold", "italic", "underline", "strike", "code", "textColor", "backgroundColor"]

  private static func orderedStyles(_ styles: JSONObject) -> JSONObject {
    var out = JSONObject()
    for key in styleOrder { if let value = styles[key] { out[key] = value } }
    for key in styles.keys where !styleOrder.contains(key) { out[key] = styles[key] }
    return out
  }

  private static func has(_ style: InlineStyle, in styles: JSONObject) -> Bool {
    styles[style.rawValue] == .bool(true)
  }

  private static func pieces(of items: [Item], link: JSONObject?) -> [Piece] {
    items.flatMap { item -> [Piece] in
      switch item {
      case .text(let text, let raw):
        let styles = orderedStyles(raw["styles"]?.objectValue ?? JSONObject())
        return [Piece(body: .text(text, styles: styles), link: link)]
      case .link(let inner, let raw):
        return pieces(of: inner, link: raw)
      case .token(let value):
        return [Piece(body: .token(value), link: link)]
      }
    }
  }

  /// `pieces` with each text piece that straddles one of `offsets` split there. The offsets are whole characters.
  private static func cut(_ pieces: [Piece], at offsets: [Int]) -> [Piece] {
    var out: [Piece] = []
    var position = 0
    for piece in pieces {
      let width = piece.width
      defer { position += width }
      guard case .text(let text, let styles) = piece.body else {
        out.append(piece)
        continue
      }
      let units = Array(text.utf16)
      var start = 0
      for offset in offsets where offset > position && offset < position + width {
        let local = offset - position
        if local > start {
          let part = String(decoding: units[start..<local], as: UTF16.self)
          out.append(Piece(body: .text(part, styles: styles), link: piece.link))
          start = local
        }
      }
      let rest = String(decoding: units[start...], as: UTF16.self)
      out.append(Piece(body: .text(rest, styles: styles), link: piece.link))
    }
    return out
  }

  /// The indices of the pieces inside `[lower, upper)`; after `cut`, a piece is wholly in or wholly out.
  private static func selectedIndices(of pieces: [Piece], lower: Int, upper: Int) -> [Int] {
    var out: [Int] = []
    var position = 0
    for (index, piece) in pieces.enumerated() {
      let width = piece.width
      if position >= lower && position + width <= upper && width > 0 { out.append(index) }
      position += width
    }
    return out
  }

  /// tiptap's `unsetMark` on one piece. A token carries no styles (Ruling 7).
  private static func removing(_ style: InlineStyle, from piece: Piece) -> Piece {
    guard case .text(let text, var styles) = piece.body else { return piece }
    styles[style.rawValue] = nil
    return Piece(body: .text(text, styles: styles), link: piece.link)
  }

  /// tiptap's `setMark` on one piece, ProseMirror's `Mark.addToSet` deciding: a run already carrying the style is
  /// untouched; code, which excludes every other mark, clears the other styles and the link; a code run takes no
  /// other style. A token carries no styles (Ruling 7).
  private static func adding(_ style: InlineStyle, to piece: Piece) -> Piece {
    guard case .text(let text, var styles) = piece.body, !has(style, in: styles) else { return piece }
    if style == .code {
      return Piece(body: .text(text, styles: ["code": .bool(true)]), link: nil)
    }
    if has(.code, in: styles) { return piece }
    styles[style.rawValue] = .bool(true)
    return Piece(body: .text(text, styles: orderedStyles(styles)), link: piece.link)
  }
}

// MARK: - Writing the pieces back

extension InlineContent {
  /// The pieces as the web writes a line (Ruling 6): each text run `{"type":"text","text":…,"styles":{…}}`, equal
  /// neighbours joined across the line, the pieces of one link gathered in it with its own keys kept, tokens as read.
  /// An empty run is dropped, as ProseMirror holds no empty text.
  fileprivate static func written(_ pieces: [Piece]) -> [Item] {
    var out: [Item] = []
    var index = pieces.startIndex
    while index < pieces.endIndex {
      let link = pieces[index].link
      var end = index + 1
      while end < pieces.endIndex, sameLink(pieces[end].link, link) { end += 1 }
      let runs = joined(pieces[index..<end])
      if let link {
        if !runs.isEmpty { out.append(.link(items: runs, raw: link)) }
      } else {
        out += runs
      }
      index = end
    }
    return out
  }

  /// One link when the fields besides `content` are the same (ProseMirror holds a link as a mark on its runs).
  private static func sameLink(_ a: JSONObject?, _ b: JSONObject?) -> Bool {
    guard var a, var b else { return a == nil && b == nil }
    a["content"] = nil
    b["content"] = nil
    return a == b
  }

  private static func joined(_ pieces: ArraySlice<Piece>) -> [Item] {
    var out: [Item] = []
    var pending: (text: String, styles: JSONObject)?
    func flush() {
      if let run = pending, !run.text.isEmpty {
        let raw: JSONObject = ["type": .string("text"), "text": .string(run.text), "styles": .object(run.styles)]
        out.append(.text(run.text, raw: raw))
      }
      pending = nil
    }
    for piece in pieces {
      switch piece.body {
      case .text(let text, let styles):
        if let run = pending, run.styles == styles {
          pending = (run.text + text, styles)
        } else {
          flush()
          pending = (text, styles)
        }
      case .token(let value):
        flush()
        out.append(.token(value))
      }
    }
    flush()
    return out
  }
}
