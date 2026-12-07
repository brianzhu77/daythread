import DaythreadCore

/// The blocker picker's state (§17.6): the latest reading of its to-do, his ticks and unticks over its links, the
/// query and the options it matches. Each change answers how the list redraws, so the view controller does no more
/// than that; the counters say how often each was done (tests).
@MainActor
final class BlockerPickerModel {
  enum Redraw: Equatable {
    case nothing
    case reload
    /// The rows of these option ids, where they are shown.
    case reconfigure([String])
  }

  let taskId: String
  /// The account it was made under; its commit goes to that account only.
  let owner: String
  /// Nil until the first reading.
  private(set) var value: BlockerPicker.Value?
  private(set) var picks = BlockerPicker.Picks()
  private(set) var query = ""
  /// Indices into `value.options`, in their order: the list's rows.
  private(set) var matches: [Int] = []
  /// The options' keys, made with the reading: a keystroke compares them and nothing else.
  private var keys: [[UInt16]] = []
  /// Times the keys were matched against the query, the list reloaded, and rows reconfigured.
  private(set) var filters = 0
  private(set) var reloads = 0
  private(set) var reconfigures = 0
  /// Times `show` looked an option's id up in what is picked (tests).
  private(set) var pickLookups = 0
  /// The picked ids by code units, made once whenever the picks or the links change, so a row's check is one lookup;
  /// `picks` stays the truth for what is sent.
  private var pickedKeys: Set<[UInt16]> = []

  init(taskId: String, owner: String) {
    self.taskId = taskId
    self.owner = owner
  }

  /// A reading: the query applied to its options. The same option ids in the same order with the same matches
  /// reconfigure only the rows whose words, reason or check changed (Questions 14); anything else reloads.
  func show(_ next: BlockerPicker.Value) -> Redraw {
    let last = value
    let lastMatches = matches
    let lastPicked = pickedKeys
    value = next
    keys = next.options.map(\.key)
    pickedKeys = Self.keys(of: picks.picked(linked: next.linked))
    matches = filtered()
    guard let last, last.sameOptionIds(as: next), matches == lastMatches else { return reloaded() }
    // Only the ids whose check turned over are looked up, and only when there are any.
    let flipped = lastPicked.symmetricDifference(pickedKeys)
    let changed = matches.compactMap { place -> String? in
      let was = last.options[place]
      let now = next.options[place]
      var drawnAlike = Self.same(was.words, now.words) && Self.same(was.why, now.why)
      if drawnAlike, !flipped.isEmpty {
        pickLookups += 1
        drawnAlike = !flipped.contains(Array(now.taskId.utf16))
      }
      return drawnAlike ? nil : now.taskId
    }
    return reconfigured(changed)
  }

  /// The search's text. The search controller hands back the text shown on focus and on Cancel with nothing typed:
  /// equal to the query, it filters nothing (Questions 15).
  func search(_ text: String) -> Redraw {
    guard !text.utf16.elementsEqual(query.utf16) else { return .nothing }
    query = text
    guard value != nil else { return .nothing }
    matches = filtered()
    return reloaded()
  }

  /// A tap on a row of the list: his check turned over; an unavailable option, or a row not listed, does nothing.
  func tap(_ row: Int) -> Redraw {
    guard let value, matches.indices.contains(row) else { return .nothing }
    let option = value.options[matches[row]]
    guard isAvailable(option) else { return .nothing }
    picks.toggle(option.taskId, linked: value.linked)
    pickedKeys = Self.keys(of: picks.picked(linked: value.linked))
    return reconfigured([option.taskId])
  }

  /// The option listed at `row`, nil past the list.
  func option(atRow row: Int) -> BlockerPicker.Option? {
    guard let value, matches.indices.contains(row) else { return nil }
    return value.options[matches[row]]
  }

  func isPicked(_ option: BlockerPicker.Option) -> Bool { pickedKeys.contains(Array(option.taskId.utf16)) }

  /// Unavailable is "would close a loop, not picked" (§17.6): a picked option is always available, so he can untick
  /// one that a later reading finds closing a loop, and its reason is drawn only once it is not picked.
  func isAvailable(_ option: BlockerPicker.Option) -> Bool { option.why == nil || isPicked(option) }

  /// What his commit sends against the latest reading's links; nil without a reading, or when nothing would change.
  var change: BlockerPicker.Change? {
    guard let value else { return nil }
    return picks.change(linked: value.linked)
  }

  private func filtered() -> [Int] {
    filters += 1
    return BlockerPicker.matching(keys, query: query)
  }

  private static func keys(of ids: [String]) -> Set<[UInt16]> { Set(ids.map { Array($0.utf16) }) }

  /// Equal by code units, nil equal only to nil.
  private static func same(_ one: String?, _ other: String?) -> Bool {
    guard let one, let other else { return one == nil && other == nil }
    return one.utf16.elementsEqual(other.utf16)
  }

  private func reloaded() -> Redraw {
    reloads += 1
    return .reload
  }

  private func reconfigured(_ ids: [String]) -> Redraw {
    guard !ids.isEmpty else { return .nothing }
    reconfigures += 1
    return .reconfigure(ids)
  }
}
