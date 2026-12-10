import DaythreadCore
import Foundation

/// Underline, which Foundation's attributes have no name for; the UIKit layer draws it.
enum InlineUnderline: AttributedStringKey {
  typealias Value = Bool
  static let name = "daythread.underline"
}

/// Marks the words a token (a chip, a page reference, an item this build does not read) is drawn with. The value
/// is the token's place in its line, so two tokens side by side stay two runs; a text view draws each as one
/// attachment, one position wide, as `InlineContent` counts it.
enum InlineToken: AttributedStringKey {
  typealias Value = Int
  static let name = "daythread.token"
}

/// A date chip as it is drawn (D81): its day, the pill's words, and the name of VoiceOver's action that opens the day.
struct ChipFace: Hashable, Sendable {
  let date: LocalDate
  /// `chipLabel(date, time, today, pageDate)`: what the pill shows and VoiceOver reads.
  let label: String
  /// `pickerLabel(date, yearOf: pageDate ?? today)`: the name of the line's custom action (Ruling 2).
  let dayName: String
  /// Whether `date` is the day of the page the chip is on: the day shown, whose chip opens nothing (Ruling 1), so it
  /// gives VoiceOver no action. False on a page with no date.
  let isPageDay: Bool

  init(date: LocalDate, label: String, dayName: String, isPageDay: Bool = false) {
    self.date = date
    self.label = label
    self.dayName = dayName
    self.isPageDay = isPageDay
  }

  /// The chip read against `today`, on the page of `pageDate`.
  init(_ mention: DateMention, today: LocalDate, pageDate: LocalDate?) {
    date = mention.date
    label = DateLabels.chipLabel(date: mention.date, time: mention.time, today: today, pageDate: pageDate)
    dayName = DateLabels.pickerLabel(mention.date, yearOf: pageDate ?? today)
    isPageDay = mention.date == pageDate
  }
}

/// On a token's run that is a date chip, its face; set only when the words are made with a today.
enum InlineDateChip: AttributedStringKey {
  typealias Value = ChipFace
  static let name = "daythread.dateChip"
}

/// A line's inline content as an attributed string, in Foundation's own attributes.
public enum InlineAttributedText {
  /// Bold, italic, strike and code from a run's `styles` (as `inlinePresentationIntent`), underline,
  /// and a link's `href` as the `link` attribute over the text inside it. A `@date` chip reads as
  /// `InlineText` gives it, a page reference as the page's title, or "Untitled".
  ///
  /// A chip that `DateMention` reads is one token run (`InlineToken`, numbered in the line's order), so a line that is
  /// only shown draws it as a line being edited does (Correction 1), with its face when `today` is given. Anything
  /// else, a page reference included, stays words among words, as 1a drew it.
  public static func make(
    _ content: JSONValue?, pageDate: LocalDate?, today: LocalDate? = nil, in workspace: Workspace
  ) -> AttributedString {
    if let text = content?.stringValue { return AttributedString(text) }
    guard let items = content?.arrayValue else { return AttributedString() }
    var chips: ShownChips? = ShownChips(pageDate: pageDate, today: today)
    var out = AttributedString()
    for item in items { out.append(piece(item, pageDate: pageDate, in: workspace, inLink: false, chips: &chips)) }
    return out
  }

  /// The words of a line being edited, item by item as `InlineContent` reads them: a run as its words with its
  /// styles, a link as its runs with the `link` attribute, and a token as the words `make` gives it, marked with
  /// `InlineToken`. A token with no words is drawn as a space, so it still takes its position. A token that
  /// `DateMention` reads gets its face when `today` is given.
  static func make(
    _ content: InlineContent, pageDate: LocalDate?, today: LocalDate? = nil, in workspace: Workspace
  ) -> AttributedString {
    var tokens = 0
    // The tokens are numbered here, item by item, not by `piece`.
    var unmarked: ShownChips? = nil
    func pieces(_ items: [InlineContent.Item], link: URL?) -> AttributedString {
      var out = AttributedString()
      for item in items {
        var piece: AttributedString
        switch item {
        case .text(let text, var raw):
          raw["text"] = .string(text)
          piece = Self.piece(.object(raw), pageDate: pageDate, in: workspace, inLink: link != nil, chips: &unmarked)
        case .link(let inner, let raw):
          let url = raw["href"]?.stringValue.flatMap { URL(string: $0) }
          piece = pieces(inner, link: url ?? link)
        case .token(let value):
          piece = Self.piece(value, pageDate: pageDate, in: workspace, inLink: link != nil, chips: &unmarked)
          if piece.characters.isEmpty { piece = AttributedString(" ") }
          piece[InlineToken.self] = tokens
          tokens += 1
          if let today, let mention = DateMention(value) {
            piece[InlineDateChip.self] = ChipFace(mention, today: today, pageDate: pageDate)
          }
        }
        if let link { piece.link = link }
        out.append(piece)
      }
      return out
    }
    return pieces(content.items, link: nil)
  }

  /// The chips of a line that is only shown, as `piece` reads them: each one's number in the line, and its face.
  private struct ShownChips {
    let pageDate: LocalDate?
    let today: LocalDate?
    var next = 0

    mutating func mark(_ piece: inout AttributedString, _ mention: DateMention) {
      piece[InlineToken.self] = next
      next += 1
      if let today { piece[InlineDateChip.self] = ChipFace(mention, today: today, pageDate: pageDate) }
    }
  }

  /// `chips`: where a chip read is marked; nil when the caller marks its tokens itself (a line being edited).
  private static func piece(
    _ item: JSONValue, pageDate: LocalDate?, in workspace: Workspace, inLink: Bool, chips: inout ShownChips?
  ) -> AttributedString {
    guard let object = item.objectValue else { return AttributedString() }
    var piece: AttributedString
    if object["type"]?.stringValue == "pageRef" {
      piece = AttributedString(title(of: object, in: workspace))
    } else if object["type"]?.stringValue == "link", !inLink, let nested = object["content"]?.arrayValue {
      piece = AttributedString()
      for inner in nested {
        piece.append(Self.piece(inner, pageDate: pageDate, in: workspace, inLink: true, chips: &chips))
      }
      if let url = object["href"]?.stringValue.flatMap({ URL(string: $0) }) {
        piece.link = url
      }
      return piece
    } else {
      // The words of the item are `InlineText`'s, so a line reads the same here as everywhere else.
      piece = AttributedString(InlineText.plain(.array([item]), pageDate: pageDate))
      if chips != nil, let mention = DateMention(item) { chips?.mark(&piece, mention) }
    }
    apply(object["styles"]?.objectValue, to: &piece)
    return piece
  }

  /// What VoiceOver reads (Correction 5): the characters, each run with a face read as its label. With no face in the
  /// words, `String(words.characters)`.
  static func spoken(_ words: AttributedString) -> String { reading(words).spoken }

  /// The spoken words (`spoken`) and the faces of the chips, in order, from one walk of the runs: it is on a
  /// keystroke's path. A chip is one run as `make` gives it; were its run ever split, it is still read once (runs of one
  /// token side by side).
  static func reading(_ words: AttributedString) -> (spoken: String, faces: [ChipFace]) {
    var spoken = ""
    var faces: [ChipFace] = []
    var lastChip: Int?
    for run in words.runs {
      guard let face = run.attributes[InlineDateChip.self] else {
        lastChip = nil
        spoken += String(words[run.range].characters)
        continue
      }
      let token = run.attributes[InlineToken.self]
      if token == nil || token != lastChip {
        spoken += face.label
        faces.append(face)
      }
      lastChip = token
    }
    return (spoken, faces)
  }

  /// The faces of the chips `reading` gave, in order, each day once (the first face of a day stands for it), leaving
  /// out the page's own day: a chip of the day shown opens nothing, so it gets no VoiceOver action. Made from that
  /// walk's faces, so a keystroke walks its line's runs no more.
  static func chipDays(_ faces: [ChipFace]) -> [ChipFace] {
    var seen: Set<LocalDate> = []
    return faces.filter { !$0.isPageDay && seen.insert($0.date).inserted }
  }

  private static func title(of object: JSONObject, in workspace: Workspace) -> String {
    let title = object["props"]?.objectValue?["pageId"]?.stringValue.flatMap { workspace.page($0)?.title }
    guard let title, !title.isEmpty else { return "Untitled" }
    return title
  }

  private static func apply(_ styles: JSONObject?, to piece: inout AttributedString) {
    guard let styles else { return }
    var intent: InlinePresentationIntent = []
    if styles["bold"]?.boolValue == true { intent.insert(.stronglyEmphasized) }
    if styles["italic"]?.boolValue == true { intent.insert(.emphasized) }
    if styles["strike"]?.boolValue == true { intent.insert(.strikethrough) }
    if styles["code"]?.boolValue == true { intent.insert(.code) }
    if !intent.isEmpty { piece.inlinePresentationIntent = intent }
    if styles["underline"]?.boolValue == true { piece[InlineUnderline.self] = true }
  }
}

#if canImport(UIKit)
  import UIKit

  extension InlineAttributedText {
    /// What a line shows: the string set in the system's fonts for `textStyle` (in the user's Dynamic Type size)
    /// and the system's colours. A link is drawn as one, but is not tappable: it carries no `.link` attribute. A
    /// token is one attachment character, at most `maxTokenWidth` wide: a date chip with a face is drawn as its pill
    /// (Ruling 3) and carries its day (`InlineTextStorage.chipDate`); any other token draws its words as the words
    /// around it are drawn. Either keeps its stored words for the pasteboard (`InlineTextStorage.tokenWords`).
    /// With `drawsTokens` false a token is its character and attributes with no attachment: no image is drawn.
    @MainActor
    static func display(
      _ text: AttributedString, textStyle: UIFont.TextStyle, bold: Bool = false, color: UIColor = .label,
      struckThrough: Bool = false, maxTokenWidth: CGFloat = .greatestFiniteMagnitude, drawsTokens: Bool = true,
      compatibleWith traits: UITraitCollection?
    ) -> NSAttributedString {
      let base = UIFont.preferredFont(forTextStyle: textStyle, compatibleWith: traits)
      let result = NSMutableAttributedString()
      for run in text.runs {
        let intent = run.inlinePresentationIntent ?? []
        var attributes: [NSAttributedString.Key: Any] = [
          .font: font(
            base, bold: bold || intent.contains(.stronglyEmphasized), italic: intent.contains(.emphasized),
            code: intent.contains(.code)),
          .foregroundColor: run.link == nil ? color : UIColor.link,
        ]
        if run.attributes[InlineUnderline.self] == true || run.link != nil {
          attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }
        // Said either way: a label whose text loses the line keeps drawing it unless told there is none.
        let struck = struckThrough || intent.contains(.strikethrough)
        attributes[.strikethroughStyle] = struck ? NSUnderlineStyle.single.rawValue : 0
        let words = NSAttributedString(string: String(text[run.range].characters), attributes: attributes)
        if run.attributes[InlineToken.self] != nil {
          let face = run.attributes[InlineDateChip.self]
          if drawsTokens {
            let drawing = traits ?? .current
            attributes[.attachment] =
              if let face {
                InlineTextStorage.pill(face.label, attributes: attributes, maxWidth: maxTokenWidth, traits: drawing)
              } else {
                InlineTextStorage.token(drawing: words, maxWidth: maxTokenWidth, traits: drawing)
              }
            // The image strikes its own words; the text view would strike the whole attachment again, symbol and
            // fill included (Ruling 3: a finished to-do's pill strikes its label only, once).
            attributes[.strikethroughStyle] = 0
          }
          if let face { attributes[InlineTextStorage.chipDate] = face.date.value }
          attributes[InlineTextStorage.tokenWords] = words.string
          result.append(NSAttributedString(string: "\u{FFFC}", attributes: attributes))
        } else {
          result.append(words)
        }
      }
      return result
    }

    private static func font(_ base: UIFont, bold: Bool, italic: Bool, code: Bool) -> UIFont {
      var descriptor = base.fontDescriptor
      if code { descriptor = descriptor.withDesign(.monospaced) ?? descriptor }
      var traits: UIFontDescriptor.SymbolicTraits = []
      if bold { traits.insert(.traitBold) }
      if italic { traits.insert(.traitItalic) }
      if !traits.isEmpty { descriptor = descriptor.withSymbolicTraits(traits) ?? descriptor }
      return UIFont(descriptor: descriptor, size: 0)
    }
  }
#endif
