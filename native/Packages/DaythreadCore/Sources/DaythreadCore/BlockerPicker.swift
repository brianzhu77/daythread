/// The blocker picker's rules (`blockerPicker`, `blockerChange`, `matchOptions`, `loopReason`): what it offers, why an
/// option would close a loop, how a query matches, what its commit sends and says. Strings, ids, code units and numbers
/// only; ids are compared by code units throughout, as the web's `===`.
public enum BlockerPicker {
  public static let title = "Blocked by"
  public static let untitled = "Untitled"
  public static let done = "Done"
  public static let search = "Search"
  public static let searchLabel = "Search Blocked by"
  public static let noOptions = "No options yet"
  public static let waitsOnThisOne = "Waits on this one"

  public struct Option: Hashable, Sendable {
    public let taskId: String
    /// The title as stored.
    public let words: String
    /// `BlockerPicker.key(words)`, made with the reading so a keystroke only compares.
    public let key: [UInt16]
    /// Nil when it may be picked; otherwise why it would close a loop.
    public let why: String?
  }

  public struct Value: Hashable, Sendable {
    public let taskId: String
    /// The to-do's title as stored.
    public let words: String
    /// The picker's subtitle: `words`, or `Untitled` when they are blank.
    public let title: String
    public let label: String
    /// `TodoIndex.linkedBlockers(of:)`: what is ticked when he has touched nothing.
    public let linked: [String]
    public let options: [Option]

    /// Nil when no to-do has the id.
    public static func of(taskId: String, in workspace: Workspace, index: TodoIndex) -> Value? {
      var walked = 0
      return BlockerPicker.of(taskId: taskId, in: workspace, index: index, walked: &walked)
    }

    /// The same option ids in the same order, by code units (a synthesised `==` compares canonically).
    public func sameOptionIds(as other: Value) -> Bool {
      options.count == other.options.count
        && zip(options, other.options).allSatisfy { $0.taskId.utf8.elementsEqual($1.taskId.utf8) }
    }
  }

  /// What the commit sends: the picked not linked, in picked order; the linked not picked, in link order.
  public struct Change: Hashable, Sendable {
    public let add: [String]
    public let remove: [String]

    public init(add: [String], remove: [String]) {
      self.add = add
      self.remove = remove
    }
  }

  /// His ticks and unticks, kept apart from the links, so that a link made or taken off elsewhere while the picker is
  /// open changes only what he did not touch (Questions 5).
  public struct Picks: Hashable, Sendable {
    private var ticked: [String] = []
    private var unticked: Set<CodeUnitKey> = []

    public init() {}

    /// The linked he has not unticked, then the ticked that are not linked.
    public func picked(linked: [String]) -> [String] {
      let linkedKeys = Set(linked.map(CodeUnitKey.init))
      return linked.filter { !unticked.contains(CodeUnitKey($0)) }
        + ticked.filter { !linkedKeys.contains(CodeUnitKey($0)) }
    }

    public func isPicked(_ taskId: String, linked: [String]) -> Bool {
      let key = CodeUnitKey(taskId)
      if linked.contains(where: { CodeUnitKey($0) == key }) { return !unticked.contains(key) }
      return ticked.contains { CodeUnitKey($0) == key }
    }

    /// Turns the check over. A tick or an untick he made is taken back first; one left standing after the links
    /// changed under it (a tick on what is now linked, an untick on what is no longer) is undone with it, so the tap is
    /// never lost.
    public mutating func toggle(_ taskId: String, linked: [String]) {
      let key = CodeUnitKey(taskId)
      let isLinked = linked.contains { CodeUnitKey($0) == key }
      if isPicked(taskId, linked: linked) {
        ticked.removeAll { CodeUnitKey($0) == key }
        if isLinked { unticked.insert(key) }
      } else {
        unticked.remove(key)
        if !isLinked { ticked.append(taskId) }
      }
    }

    public func change(linked: [String]) -> Change? {
      BlockerPicker.change(linked: linked, picked: picked(linked: linked))
    }
  }

  /// `blockedByLabel`.
  public static func label(linkedCount: Int) -> String {
    linkedCount == 0 ? "Blocked by…" : "Blocked by \(linkedCount)…"
  }

  /// A name as `matchOptions` compares it: trimmed by JavaScript's `trim()`, lowercased, as UTF-16 code units.
  /// The web's `nameKey` (`property-values.ts:78`) lowers with `toLocaleLowerCase()`; this lowers without a locale, so
  /// under a Turkish, Azeri or Lithuanian device language the web's answer differs (a capital I). If that is wrong: one
  /// locale argument.
  public static func key(_ name: String) -> [UInt16] {
    let trimmed = JavaScriptSpace.trimmed(name)
    guard trimmed.unicodeScalars.contains(capitalSigma) else { return Array(trimmed.lowercased().utf16) }
    return Array(lowercasedWithFinalSigma(trimmed).utf16)
  }

  private static let capitalSigma: Unicode.Scalar = "\u{3A3}"

  /// Swift's `lowercased()` maps each scalar alone, so `Σ` always gives `σ`; JavaScript's applies Unicode's
  /// Final_Sigma context and gives `ς` at a word's end. Each run between capital sigmas is lowered by Swift as before.
  private static func lowercasedWithFinalSigma(_ text: String) -> String {
    let scalars = Array(text.unicodeScalars)
    var lowered = String.UnicodeScalarView()
    var run = String.UnicodeScalarView()
    for (position, scalar) in scalars.enumerated() {
      guard scalar == capitalSigma else {
        run.append(scalar)
        continue
      }
      lowered.append(contentsOf: String(run).lowercased().unicodeScalars)
      run = String.UnicodeScalarView()
      lowered.append(isFinal(at: position, in: scalars) ? "\u{3C2}" : "\u{3C3}")
    }
    lowered.append(contentsOf: String(run).lowercased().unicodeScalars)
    return String(lowered)
  }

  /// Final_Sigma: a cased letter before it, past any case-ignorable ones, and none after it, past the same.
  private static func isFinal(at position: Int, in scalars: [Unicode.Scalar]) -> Bool {
    var before = position - 1
    while before >= 0, scalars[before].properties.isCaseIgnorable { before -= 1 }
    guard before >= 0, scalars[before].properties.isCased else { return false }
    var after = position + 1
    while after < scalars.count, scalars[after].properties.isCaseIgnorable { after += 1 }
    return !(after < scalars.count && scalars[after].properties.isCased)
  }

  /// The indices of the keys that hold the query's key as a run of code units, in order; every index for a query
  /// blank after the trim.
  public static func matching(_ keys: [[UInt16]], query: String) -> [Int] {
    let wanted = key(query)
    guard !wanted.isEmpty else { return Array(keys.indices) }
    return keys.indices.filter { holds(keys[$0], wanted) }
  }

  private static func holds(_ text: [UInt16], _ run: [UInt16]) -> Bool {
    guard run.count <= text.count else { return false }
    for start in 0...(text.count - run.count) where text[start] == run[0] {
      if text[start..<(start + run.count)].elementsEqual(run) { return true }
    }
    return false
  }

  /// `blockerChange`; nil when nothing would change.
  public static func change(linked: [String], picked: [String]) -> Change? {
    let linkedKeys = Set(linked.map(CodeUnitKey.init))
    let pickedKeys = Set(picked.map(CodeUnitKey.init))
    let add = picked.filter { !linkedKeys.contains(CodeUnitKey($0)) }
    let remove = linked.filter { !pickedKeys.contains(CodeUnitKey($0)) }
    return add.isEmpty && remove.isEmpty ? nil : Change(add: add, remove: remove)
  }

  /// The server's words for a change (`workspace.ts:1101`), for an answer that carries no receipt. `addedTitle` is the
  /// title of the one added, when one is.
  public static func notice(_ change: Change, addedTitle: String?) -> String {
    if change.add.count == 1, change.remove.isEmpty, let named = addedTitle.map(JavaScriptSpace.trimmed),
      !named.isEmpty
    {
      return "Blocked by \(named)"
    }
    if change.add.isEmpty {
      return change.remove.count == 1 ? "Unblocked" : "\(change.remove.count) blockers taken off"
    }
    return "Blockers changed"
  }

  /// `walked` counts the links both walks visit.
  static func of(taskId: String, in workspace: Workspace, index: TodoIndex, walked: inout Int) -> Value? {
    guard let task = index.task(taskId) else { return nil }
    let own = CodeUnitKey(taskId)
    let linked = index.linkedBlockers(of: taskId)
    let linkedKeys = Set(linked.map(CodeUnitKey.init))
    let waiting = waitingOn(taskId, links: index.links, walked: &walked)
    var deleted: [CodeUnitKey: String]?
    var seen = Set<CodeUnitKey>()
    var options: [Option] = []
    for candidate in workspace.tasks {
      let key = CodeUnitKey(candidate.id)
      // The first to-do of an id is the to-do (`index.task`); a later one of that id is never offered.
      guard seen.insert(key).inserted, key != own, !JavaScriptSpace.trimmed(candidate.title).isEmpty else { continue }
      let isLinked = linkedKeys.contains(key)
      guard isLinked || index.isLive(candidate.id) else { continue }
      var why: String?
      if !isLinked, waiting.contains(key) {
        if deleted == nil { deleted = deletedTitles(in: workspace) }
        why = loopReason(from: candidate.id, to: taskId, index: index, deleted: deleted ?? [:], walked: &walked)
      }
      options.append(Option(taskId: candidate.id, words: candidate.title, key: Self.key(candidate.title), why: why))
    }
    return Value(
      taskId: taskId, words: task.title,
      title: JavaScriptSpace.trimmed(task.title).isEmpty ? untitled : task.title,
      label: label(linkedCount: linked.count), linked: linked, options: options)
  }

  /// Every id that already waits on `taskId` through the links, in force or not: what would close a loop as its
  /// blocker. One breadth-first walk from it along `blocker -> [blocked]`, so a cycle elsewhere is never entered.
  private static func waitingOn(
    _ taskId: String, links: [(blocked: String, blocker: String)], walked: inout Int
  ) -> Set<CodeUnitKey> {
    guard !links.isEmpty else { return [] }
    var blockedBy: [CodeUnitKey: [String]] = [:]
    for link in links { blockedBy[CodeUnitKey(link.blocker), default: []].append(link.blocked) }
    let own = CodeUnitKey(taskId)
    var visited: Set<CodeUnitKey> = [own]
    var queue = [own]
    var head = 0
    while head < queue.count {
      let at = queue[head]
      head += 1
      for next in blockedBy[at] ?? [] {
        walked += 1
        let key = CodeUnitKey(next)
        if visited.insert(key).inserted { queue.append(key) }
      }
    }
    visited.remove(own)
    return visited
  }

  /// `loopReason` for an option already known to wait on `taskId`: `loopThrough`'s breadth-first path from the option
  /// along `blocked -> [blocker]` in link order, and the first id on it that is no to-do and is a deleted one.
  private static func loopReason(
    from optionId: String, to taskId: String, index: TodoIndex, deleted: [CodeUnitKey: String], walked: inout Int
  ) -> String? {
    let start = CodeUnitKey(optionId)
    let target = CodeUnitKey(taskId)
    var from: [CodeUnitKey: CodeUnitKey] = [:]
    var ids: [CodeUnitKey: String] = [start: optionId]
    var queue = [start]
    var head = 0
    while head < queue.count {
      let at = queue[head]
      head += 1
      if at == target {
        var path: [CodeUnitKey] = []
        var step: CodeUnitKey? = at
        while let here = step {
          path.append(here)
          step = from[here]
        }
        for key in path.reversed() {
          guard let id = ids[key], index.task(id) == nil, let title = deleted[key] else { continue }
          let named = JavaScriptSpace.trimmed(title)
          return "Would make a loop through \(named.isEmpty ? "a to-do" : named) (deleted)"
        }
        return waitsOnThisOne
      }
      for next in index.blockerIds(ofBlocked: at) {
        walked += 1
        let key = CodeUnitKey(next)
        guard key != start, from[key] == nil else { continue }
        from[key] = at
        ids[key] = next
        queue.append(key)
      }
    }
    return nil
  }

  /// `deletedTasks`' titles by id, the first of an id; a title that is not a string reads as blank.
  private static func deletedTitles(in workspace: Workspace) -> [CodeUnitKey: String] {
    var titles: [CodeUnitKey: String] = [:]
    for entry in workspace.rest["deletedTasks"]?.arrayValue ?? [] {
      guard let object = entry.objectValue, let id = object["id"]?.stringValue else { continue }
      let key = CodeUnitKey(id)
      if titles[key] == nil { titles[key] = object["title"]?.stringValue ?? "" }
    }
    return titles
  }
}
