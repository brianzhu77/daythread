/// A row of the page's list that is not a line of the page's document: the caret never enters it, it is not saved,
/// selected, copied, dragged or counted as a line. The host says where it goes and what it shows; the list knows
/// nothing of what it stands for and reports which of its actions was used.
public struct GuestRow: Hashable, Sendable {
  /// The row it is drawn as: the column its words take, and its leading mark.
  public enum Kind: Hashable, Sendable {
    /// In a to-do's column, a dashed circle where a to-do has its circle.
    case todo
    /// In a bullet's column, a small dashed dot where a bullet has its dot.
    case bullet
    /// As a paragraph, with no mark.
    case line
    /// In a to-do's words column with no mark: a leading text column, then the words; the small text under the words.
    case timed(LeadingText)
    /// A small heading of the guests after it: footnote, in a to-do's words column, no mark, read by VoiceOver as a
    /// header. Never has a tap or actions.
    case label
  }

  /// The text of a `timed` guest's leading column (`10:30 AM`).
  public struct LeadingText: Hashable, Sendable {
    public let text: String
    /// Tertiary instead of secondary.
    public let quiet: Bool
    /// The column is as wide as the widest of these at the text size (body, tabular figures), so the rows' words line
    /// up; never narrower than `text`.
    public let widest: [String]

    public init(text: String, quiet: Bool = false, widest: [String]) {
      self.text = text
      self.quiet = quiet
      self.widest = widest
    }
  }

  /// One of the system's label colours.
  public enum Ink: Hashable, Sendable { case primary, secondary, tertiary }

  public enum Place: Hashable, Sendable {
    /// After the line (a row of the list) of that id; nil: before the page's first line. After a line that is not in
    /// the list: see `replacing`.
    case after(lineID: String?)
    /// In the place of the line (a row of the list) of that id, while that line has no words, no inline item and no
    /// row nested under it, and is not the line he is in (the line whose text view has the keyboard, the line being
    /// composed in, or the line the caret is being put in): the line is then not in the list, though it stays a line
    /// of the page, in its document and saved as it is. Otherwise drawn after that line and the rows nested under it.
    /// A key does to that line what the page does (`EditablePage.press`), the list adds no rule: Backspace under an
    /// empty paragraph moves the line up into its place, so the line leaves the page and the guest is drawn nowhere
    /// until the host hands guests again.
    ///
    /// A guest placed `after` a line that is not in the list is drawn in that line's place too, with those in its
    /// place, all in the order given.
    case replacing(lineID: String)
  }

  /// A trailing button: a system symbol, its label (`Apply Buy milk`, for Voice Control and Full Keyboard Access),
  /// and the name of the row's custom action for VoiceOver (`Apply`). A menu is the small text's (`Menu`).
  public struct Action: Hashable, Sendable {
    public let id: String
    public let symbol: String
    public let label: String
    public let spokenName: String

    public init(id: String, symbol: String, label: String, spokenName: String) {
      self.id = id
      self.symbol = symbol
      self.label = label
      self.spokenName = spokenName
    }
  }

  /// What a tap on the row itself does (its buttons excepted), and VoiceOver's activation: reported through
  /// `onGuestAction(guestID, tap.id)`: a row pressed as a whole, such as a fold or a row that opens what it names.
  public struct Tap: Hashable, Sendable {
    public let id: String
    /// A fold's state, drawn as the system's disclosure chevron at the row's trailing end; nil: no chevron.
    public let disclosure: Disclosure?

    public init(id: String, disclosure: Disclosure? = nil) {
      self.id = id
      self.disclosure = disclosure
    }
  }

  public enum Disclosure: Hashable, Sendable { case folded, open }

  /// A menu button at the end of the small text: its title (`Another day`) after ` · `, in the small text's ink at its
  /// size, with the system's pop-up indicator; its label for Voice Control and Full Keyboard Access; the menu's title and
  /// items. The list reports `(guest id, item id)` through `onGuestAction`, as a button's.
  public struct Menu: Hashable, Sendable {
    public struct Item: Hashable, Sendable {
      public let id: String
      public let title: String
      /// The row's custom action for VoiceOver (`Move to Sat, Nov 28`).
      public let spokenName: String

      public init(id: String, title: String, spokenName: String) {
        self.id = id
        self.title = title
        self.spokenName = spokenName
      }
    }

    public let title: String
    public let label: String
    public let menuTitle: String
    public let items: [Item]

    public init(title: String, label: String, menuTitle: String, items: [Item]) {
      self.title = title
      self.label = label
      self.menuTitle = menuTitle
      self.items = items
    }
  }

  public let id: String
  public let place: Place
  public let kind: Kind
  /// The column it is drawn in, as a line's depth.
  public let depth: Int
  public let words: String
  /// The small text under the words (`Thu 11/19`); "" for none.
  public let detail: String
  /// The small text as VoiceOver reads it; nil: as shown.
  public let spokenDetail: String?
  /// What VoiceOver calls this kind of row, read before its words (`Suggestion`). The host's word: the list has
  /// none of its own for a guest.
  public let spokenKind: String
  public let actions: [Action]
  /// Nil: a tap on the row does nothing.
  public let tap: Tap?
  /// The words' ink (default secondary, a suggestion's); a dimmed guest draws everything tertiary.
  public let wordsInk: Ink
  /// The small text's ink (default secondary).
  public let detailInk: Ink
  /// A system symbol before the small text, in its ink, at its size; nil: none.
  public let detailSymbol: String?
  /// A menu button at the end of the small text; nil: none. A guest tapped whole (`tap`) has no menu: the button's
  /// touch area would take part of the row's tap.
  public let menu: Menu?

  public init(
    id: String, place: Place, kind: Kind, depth: Int = 0, words: String, detail: String,
    spokenDetail: String? = nil, spokenKind: String, actions: [Action], tap: Tap? = nil, wordsInk: Ink = .secondary,
    detailInk: Ink = .secondary, detailSymbol: String? = nil, menu: Menu? = nil
  ) {
    self.menu = menu
    self.id = id
    self.place = place
    self.kind = kind
    self.depth = depth
    self.words = words
    self.detail = detail
    self.spokenDetail = spokenDetail
    self.spokenKind = spokenKind
    self.actions = actions
    self.tap = tap
    self.wordsInk = wordsInk
    self.detailInk = detailInk
    self.detailSymbol = detailSymbol
  }

  /// How VoiceOver reads the row: `<spokenKind>, <leading text>, <words>, <small text>`, each left out when empty
  /// (`Fix the bike, Thu 11/19`; `10:30 AM, Standup with Lu, Thu, Oct 22 · Notes`).
  var spokenLabel: String {
    let leading = if case .timed(let leading) = kind { leading.text } else { "" }
    return [spokenKind, leading, words, spokenDetail ?? detail].filter { !$0.isEmpty }.joined(separator: ", ")
  }
}

/// Internal: an item of the list, a line (a row of `BlockRows`) or a guest; a guest's id is never read as a line's.
enum ListItem: Hashable, Sendable {
  case line(String)
  case guest(String)

  /// The list's items: the lines in order, each guest after its line (several on one line in the order given; those
  /// placed before the first line first). A guest whose line is not among `lines` is not drawn.
  ///
  /// A guest in the place of a line (`replacing`) takes that line's place when `hideable` agrees, and the line is left
  /// out (`hidden`); otherwise it follows the line and the rows nested under it (the rows after it that are deeper, by
  /// `depths`). `hideable` is asked only of lines a guest is in the place of.
  static func items(lines: [String], guests: [GuestRow], depths: [String: Int], hideable: (String) -> Bool)
    -> (items: [ListItem], hidden: Set<String>)
  {
    guard !guests.isEmpty else { return (lines.map(ListItem.line), []) }
    var leading: [ListItem] = []
    var after: [String: [ListItem]] = [:]
    var hidden: Set<String> = []
    var shown: Set<String> = []
    // Where each line is, looked up only when a guest is in the place of one.
    lazy var positions = Dictionary(lines.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
    for guest in guests {
      switch guest.place {
      case .after(nil): leading.append(.guest(guest.id))
      case .after(let lineID?): after[lineID, default: []].append(.guest(guest.id))
      case .replacing(let lineID):
        guard let position = positions[lineID] else { continue }
        if hidden.contains(lineID) || (!shown.contains(lineID) && hideable(lineID)) {
          hidden.insert(lineID)
          after[lineID, default: []].append(.guest(guest.id))
          continue
        }
        shown.insert(lineID)
        let depth = depths[lineID] ?? 0
        let nested = lines[(position + 1)...].prefix { (depths[$0] ?? 0) > depth }
        after[nested.last ?? lineID, default: []].append(.guest(guest.id))
      }
    }
    var items = leading
    items.reserveCapacity(lines.count + guests.count)
    for line in lines {
      if !hidden.contains(line) { items.append(.line(line)) }
      if let guests = after[line] { items.append(contentsOf: guests) }
    }
    return (items, hidden)
  }
}
