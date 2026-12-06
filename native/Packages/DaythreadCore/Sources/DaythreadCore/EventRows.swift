/// The events rows of a day page (`EventRows`, `rowsFor`, `eventsAnchor`), from the index alone.
public struct EventRows: Hashable, Sendable {
  /// `eventsAnchor`: after the block `afterId` (nil: before the page's first line); `labelled` with no `Events` heading.
  public struct Anchor: Hashable, Sendable {
    public let afterId: String?
    public let labelled: Bool
  }

  public struct Row: Hashable, Sendable {
    public enum Ink: Hashable, Sendable { case label, secondary, tertiary }
    public let eventId: String
    /// `rowTime`: `10:30 AM`, `All day`.
    public let time: String
    /// `All day`: drawn in the tertiary colour.
    public let timeIsQuiet: Bool
    /// The title, or `Untitled event`.
    public let title: String
    /// Secondary when the chip is on this page (it outranks untitled), tertiary when untitled, else the label colour.
    public let titleInk: Ink
    /// `backLabel`, from `linePlace(ofEvent:)`.
    public let place: String
    /// `target(ofEvent:)` when it `opensADay`; nil: no tap.
    public let target: LineTarget.Resolved?

    /// `10:30 AM, Standup with Lu, Thu, Oct 22 · Notes`.
    public var spokenLabel: String { "\(time), \(title), \(place)" }
  }

  public let rows: [Row]
  public let anchor: Anchor

  /// The day's events (`index.events(on: day)`) less those whose chip is in a line of this page's own `Events` section
  /// (the lines under its top-level heading titled `Events`, nested lines included, to the next heading of that level or
  /// higher: `DraftPlanning`'s section rule), with their words, inks and targets; nil when none is left. `blocks` are the
  /// page's top-level blocks as the list draws them, parsed by the caller. Reads no page.
  ///
  /// `pageId` nil is the web's `page={null}`, a later day with no page: `blocks` is `[]`, no event is "here", no
  /// section is the page's own, and the anchor is `eventsAnchor` of an empty document (`afterId` nil, `labelled`).
  public static func of(blocks: [Block], pageId: String?, day: LocalDate, index: TodoIndex) -> EventRows? {
    let heading = EventWords.eventsHeading(in: blocks)
    let own = ownLines(under: heading, in: blocks)
    let rows = index.events(on: day).compactMap { event -> Row? in
      let here = pageId.map { event.pageId.hasSameCodeUnits(as: $0) } ?? false
      if here, own.contains(CodeUnitKey(event.lineId)) { return nil }
      return row(of: event, here: here, index: index)
    }
    guard !rows.isEmpty else { return nil }
    // `eventsAnchor`
    if let heading { return EventRows(rows: rows, anchor: Anchor(afterId: heading, labelled: false)) }
    let at = DraftPlanning.broughtInsertIndex(in: blocks, isTask: { index.task($0) != nil })
    return EventRows(rows: rows, anchor: Anchor(afterId: at > 0 ? blocks[at - 1].id : nil, labelled: true))
  }

  /// `eventsSection`: every line under the heading, nested ones too, not the heading itself.
  private static func ownLines(under headingId: String?, in blocks: [Block]) -> Set<CodeUnitKey> {
    guard let headingId, let start = blocks.firstIndex(where: { $0.id.hasSameCodeUnits(as: headingId) }),
      blocks[start].type == "heading"
    else { return [] }
    let section = DraftPlanning.section(startingAt: start, in: blocks)
    return Set(blocks[section].dropFirst().flatMap(\.flattened).map { CodeUnitKey($0.id) })
  }

  private static func row(of event: DayEvent, here: Bool, index: TodoIndex) -> Row? {
    guard let place = index.linePlace(ofEvent: event.id) else { return nil }
    let untitled = event.title.isEmpty
    let time = EventWords.rowTime(event.time)
    let target = index.target(ofEvent: event.id)
    return Row(
      eventId: event.id, time: time, timeIsQuiet: event.time == nil, title: untitled ? "Untitled event" : event.title,
      titleInk: here ? .secondary : untitled ? .tertiary : .label, place: backLabel(place, here: here),
      target: target?.opensADay == true ? target : nil)
  }

  /// `backLabel`: `in Notes` or `on this page` here, else `Thu, Oct 22 · Notes` on a day page, `Trip notes` on a
  /// document page (`Untitled` for none).
  private static func backLabel(_ place: EventLinePlace, here: Bool) -> String {
    if here { return place.section.isEmpty ? "on this page" : "in \(place.section)" }
    let words = place.pageDate.map(DayWords.longLabel) ?? (place.pageTitle.isEmpty ? "Untitled" : place.pageTitle)
    return !place.section.isEmpty && place.pageDate != nil ? "\(words) · \(place.section)" : words
  }
}

extension EventWords {
  /// `rowTime`: `10:30 AM`, `3:00 PM`, `All day` for no time.
  public static func rowTime(_ time: String?) -> String {
    guard let time else { return "All day" }
    let parts = time.split(separator: ":").compactMap { Int($0) }
    guard parts.count == 2 else { return time }
    let (hour, minute) = (parts[0], parts[1])
    return "\(hour % 12 == 0 ? 12 : hour % 12):\(minute < 10 ? "0" : "")\(minute) \(hour < 12 ? "AM" : "PM")"
  }
}
