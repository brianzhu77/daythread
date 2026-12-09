/// Where a moved line lands against its target: as the target's sibling, before or after it.
public enum MovePlace: String, Sendable, Hashable { case before, after }

/// The web's `{ id, place }` of a drop.
public struct MoveTarget: Sendable, Hashable {
  public var id: String
  public var place: MovePlace

  public init(id: String, place: MovePlace) {
    self.id = id
    self.place = place
  }
}

/// Moving a line in the page: `moveInTree` and `sectionRange` (`line-move.ts`, `editor-document.ts`), and the two words
/// a move says (`heldLabel`, `movedNotice`). Ids are compared by code units, as the web's `===` does.
extension EditablePage {
  /// What a press on the block `id` holds (`sectionRange`): a top-level heading's section; any other top-level block,
  /// or a block at any depth of any type, itself. Nil when the page is not readable, holds no block of that id, or
  /// holds that id more than once.
  public func held(by id: String) -> [String]? {
    guard isReadable, idCounts()[CodeUnitKey(id), default: 0] == 1 else { return nil }
    guard let start = blocks.firstIndex(where: { $0.id.hasSameCodeUnits(as: id) }) else { return [id] }
    guard blocks[start].type == "heading" else { return [blocks[start].id] }
    return DraftPlanning.section(startingAt: start, in: blocks).map { blocks[$0].id }
  }

  /// `moveInTree`: the page with `moving` (document order, each with its children) taken out at every depth and put
  /// before or after `target` as its siblings. Nil when nothing would move: `moving` empty, the target among them or
  /// inside what is held, no held block on the page, an id held or targeted that the page holds more than once, or an
  /// unreadable page. The page is marked changed only when its blocks differ, so an unchanged move keeps the stored
  /// string. `singleDeleteIds`, `pageDate` and `makeID` are kept.
  public func move(_ moving: [String], to target: MoveTarget) -> EditablePage? {
    guard isReadable else { return nil }
    let ids = Set(moving.map(CodeUnitKey.init))
    let targetKey = CodeUnitKey(target.id)
    guard !ids.isEmpty, !ids.contains(targetKey) else { return nil }
    // The web would put what is held beside every copy of a repeated id: refused here, before anything moves.
    let counts = idCounts()
    guard counts[targetKey, default: 0] <= 1, !ids.contains(where: { counts[$0, default: 0] > 1 }) else { return nil }

    var held: [Block] = []
    func strip(_ list: [Block]) -> [Block] {
      var kept: [Block] = []
      for block in list {
        if ids.contains(CodeUnitKey(block.id)) {
          held.append(block)
        } else if block.children.isEmpty {
          kept.append(block)
        } else {
          var copy = block
          copy.children = strip(block.children)
          kept.append(copy)
        }
      }
      return kept
    }
    let rest = strip(blocks)
    guard !held.isEmpty else { return nil }

    var placed = false
    func put(_ list: [Block]) -> [Block] {
      var out: [Block] = []
      for block in list {
        var kept = block
        if !block.children.isEmpty { kept.children = put(block.children) }
        guard CodeUnitKey(block.id) == targetKey else {
          out.append(kept)
          continue
        }
        placed = true
        out.append(contentsOf: target.place == .before ? held + [kept] : [kept] + held)
      }
      return out
    }
    let moved = put(rest)
    guard placed else { return nil }

    var page = self
    page.setMovedBlocks(moved)
    return page
  }

  /// `heldLabel` over the blocks of `held` (the first one's words; `held.count - 1` others).
  public func heldLabel(_ held: [String]) -> String {
    guard let first = held.first.flatMap(firstBlock(withID:)) else { return "" }
    let typed = JavaScriptSpace.trimmed(InlineText.plain(first.content, pageDate: nil))
    let words =
      typed.isEmpty
      ? (first.type == "image" ? "Image" : first.type == "syncedBlock" ? "Synced block" : "Empty line") : typed
    // JavaScript's `[...words]` cuts by code points, never inside a pair.
    let scalars = Array(words.unicodeScalars)
    var label = words
    if scalars.count > 40 {
      var cut = String.UnicodeScalarView()
      cut.append(contentsOf: scalars.prefix(39))
      label = JavaScriptSpace.trimmedEnd(String(cut)) + "\u{2026}"
    }
    if held.count > 1 { label += " \u{00B7} \(held.count - 1) \(held.count == 2 ? "line" : "lines")" }
    return label
  }

  /// `movedNotice` of the first of `held`.
  public func movedNotice(_ held: [String]) -> String {
    let words = held.first.flatMap(firstBlock(withID:)).map { InlineText.plain($0.content, pageDate: nil) } ?? ""
    return "Moved '\(words.isEmpty ? "block" : words)'"
  }

  /// How many blocks hold each id, at every depth of every kind (a synced block's inside included).
  private func idCounts() -> [CodeUnitKey: Int] {
    var counts: [CodeUnitKey: Int] = [:]
    func walk(_ list: [Block]) {
      for block in list {
        counts[CodeUnitKey(block.id), default: 0] += 1
        walk(block.children)
      }
    }
    walk(blocks)
    return counts
  }

  private func firstBlock(withID id: String) -> Block? {
    func search(_ list: [Block]) -> Block? {
      for block in list {
        if block.id.hasSameCodeUnits(as: id) { return block }
        if let found = search(block.children) { return found }
      }
      return nil
    }
    return search(blocks)
  }
}
