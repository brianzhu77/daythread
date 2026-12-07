/// One of a row's blockers in force (`TaskListBlocker`): its title as stored and the line opening it goes to. Its
/// ids compare by code units, as `ItemID`'s do: `Row`'s equality decides whether a cell is reconfigured, and a
/// blocker's id changed only in its normalisation would leave the cell holding the old one. The words compare as
/// `String`s.
public struct Blocker: Hashable, Sendable {
  /// A row of the blocker on a live page; `day` is the page's date when it is a day page.
  public struct Line: Hashable, Sendable {
    public let pageId: String
    public let blockId: String
    public let day: LocalDate?

    public init(pageId: String, blockId: String, day: LocalDate?) {
      self.pageId = pageId
      self.blockId = blockId
      self.day = day
    }

    public static func == (lhs: Line, rhs: Line) -> Bool {
      lhs.pageId.hasSameCodeUnits(as: rhs.pageId) && lhs.blockId.hasSameCodeUnits(as: rhs.blockId)
        && lhs.day == rhs.day
    }

    public func hash(into hasher: inout Hasher) {
      hasher.combine(CodeUnitKey(pageId))
      hasher.combine(CodeUnitKey(blockId))
      hasher.combine(day)
    }
  }

  public let taskId: String
  public let words: String
  /// `Blockers.line(of:index:)`: its row on its own page (`sourcePageId`), else its first; nil when no row is on a
  /// live page.
  public let line: Line?

  public init(taskId: String, words: String, line: Line?) {
    self.taskId = taskId
    self.words = words
    self.line = line
  }

  public static func == (lhs: Blocker, rhs: Blocker) -> Bool {
    lhs.taskId.hasSameCodeUnits(as: rhs.taskId) && lhs.words == rhs.words && lhs.line == rhs.line
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(CodeUnitKey(taskId))
    hasher.combine(words)
    hasher.combine(line)
  }

  /// Where a tap opens it: its line on a live day page; nil for a line on any other page, or none.
  public var opens: (day: LocalDate, blockId: String)? {
    guard let line, let day = line.day else { return nil }
    return (day, line.blockId)
  }
}

extension TaskLists {
  /// A blocker was born in the lists; the day's row holds it too.
  public typealias Blocker = DaythreadCore.Blocker
}
