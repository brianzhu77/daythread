import Foundation
import Testing

@testable import DaythreadCore

/// `String.prototype.localeCompare` as `getUpcomingByDate` orders ids, against `tasks/collation.json`.
@Suite struct CollationTests {
  private static func sign(_ result: ComparisonResult) -> Int {
    switch result {
    case .orderedAscending: -1
    case .orderedSame: 0
    case .orderedDescending: 1
    }
  }

  @Test func the_order_is_the_webs() throws {
    let file = try Fixtures.object("tasks/collation.json")
    let order = (file["order"]?.arrayValue ?? []).compactMap(\.stringValue)
    #expect(order.count == 95)
    let sorted = order.sorted { JavaScriptCollation.compare($0, $1) == .orderedAscending }
    #expect(sorted == order)

    let pairs = file["pairs"]?.arrayValue ?? []
    #expect(!pairs.isEmpty)
    for pair in pairs {
      let parts = try #require(pair.arrayValue)
      let first = try #require(parts[0].stringValue)
      let second = try #require(parts[1].stringValue)
      let wanted = try #require(parts[2].intValue)
      #expect(Self.sign(JavaScriptCollation.compare(first, second)) == wanted, "\(first) against \(second)")
    }
  }

  /// The answers of the web's `localeCompare` (en-US), worked in Node and each following from the fixture's rule:
  /// primary weights first (a shorter string leads one it prefixes), then the case of the first letter that differs.
  @Test func whole_strings_are_ordered_by_letters_first_then_by_case_left_to_right() {
    let pairs: [(String, String, Int)] = [
      ("A", "ab", -1), ("aB", "Ab", -1), ("Ab", "aB", 1), ("aBc", "AbC", -1), ("abC", "aBc", -1),
      ("a", "B", -1), ("Cb", "cB", 1),
    ]
    for (first, second, wanted) in pairs {
      #expect(Self.sign(JavaScriptCollation.compare(first, second)) == wanted, "\(first) against \(second)")
    }
  }

  @Test func a_character_outside_ascii_sorts_after_every_ascii_one() {
    #expect(JavaScriptCollation.compare("a\u{E9}", "az") == .orderedDescending)
    #expect(JavaScriptCollation.compare("\u{E9}", "\u{E9}") == .orderedSame)
    #expect(JavaScriptCollation.compare("Z", "\u{E9}") == .orderedAscending)
    #expect(JavaScriptCollation.compare("B", "B\u{E9}") == .orderedAscending)
  }

  @Test(arguments: ["B", "C"])
  func a_non_ascii_id_makes_one_order_whatever_the_input_order(capital: String) {
    let ids = ["a", capital, capital + "\u{E9}"]
    let orders = [
      [0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0],
    ].map { permutation in
      permutation.map { ids[$0] }.sorted { JavaScriptCollation.compare($0, $1) == .orderedAscending }
    }
    #expect(Set(orders).count == 1, "\(orders)")
    #expect(orders[0] == ids)
  }

  /// A seeded generator, so a failure repeats.
  private struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
      state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return state
    }
  }

  @Test func the_order_is_total_over_mixed_strings() {
    var generator = Seeded(state: 20_261_201)
    let alphabet = Array("aAbBzZ09 -_.:\u{E9}\u{C9}\u{FC}\u{65E5}\u{1F600}").map(String.init) + ["e\u{301}"]
    let strings = (0..<300).map { _ in
      (0..<Int.random(in: 0...5, using: &generator)).map { _ in alphabet.randomElement(using: &generator)! }.joined()
    }
    func order(_ a: String, _ b: String) -> Int { Self.sign(JavaScriptCollation.compare(a, b)) }

    for (position, first) in strings.enumerated() {
      for second in strings[position...] { #expect(order(first, second) == -order(second, first), "\(first) \(second)") }
    }
    for _ in 0..<30_000 {
      let (x, y, z) = (
        strings.randomElement(using: &generator)!, strings.randomElement(using: &generator)!,
        strings.randomElement(using: &generator)!
      )
      if order(x, y) <= 0, order(y, z) <= 0 { #expect(order(x, z) <= 0, "\(x) \(y) \(z)") }
    }
    let reference = strings.sorted { JavaScriptCollation.compare($0, $1) == .orderedAscending }
    for _ in 0..<3 {
      let shuffled = strings.shuffled(using: &generator)
      #expect(shuffled.sorted { JavaScriptCollation.compare($0, $1) == .orderedAscending } == reference)
    }
  }

  /// -1, 0 or 1 as two keys' `<` and `==` answer: the order the bytes must keep.
  private static func keyOrder(_ first: String, _ second: String) -> Int {
    let (a, b) = (JavaScriptCollation.key(first), JavaScriptCollation.key(second))
    return a < b ? -1 : a == b ? 0 : 1
  }

  private static func signum(_ value: Int) -> Int { value < 0 ? -1 : value > 0 ? 1 : 0 }

  /// Strings at the encoding's edges: the last scalar whose weight is one byte (U+009E, weight 253) and the first
  /// written as four (U+009F, weight 254), a C1 control (U+0085), scalars above U+FFFF, and prefixes of each.
  private static let edges = [
    "\u{9E}", "\u{9F}", "a\u{9E}", "a\u{9F}", "\u{9E}\u{9F}", "\u{9F}\u{9E}", "\u{85}", "a\u{85}b", "\u{1F600}",
    "\u{1F600}a", "~", "Z", "z\u{9F}", "\u{FFFF}", "\u{10000}", "\u{10FFFF}",
  ]

  /// A string's bytes, compared by one `memcmp` (`order(_:_:)`), answer as its key's `<` and `==` do, for every pair of
  /// mixed strings, the encoding's edges, prefixes and case differences included.
  @Test func one_run_of_bytes_orders_strings_as_their_keys_do() {
    var generator = Seeded(state: 20_261_202)
    let alphabet =
      Array("aAbBzZ09 -_.:\u{E9}\u{C9}\u{FC}\u{65E5}\u{1F600}\u{9E}\u{9F}").map(String.init) + ["e\u{301}"]
    let strings =
      ["", "a", "A", "ab", "aB", "Ab", "past-2026-11-24-1", "past-2026-11-24-10", "past-2026-11-3-1"] + Self.edges
      + (0..<200).map { _ in
        (0..<Int.random(in: 0...5, using: &generator)).map { _ in alphabet.randomElement(using: &generator)! }.joined()
      }
    for first in strings {
      for second in strings {
        let got = JavaScriptCollation.order(
          JavaScriptCollation.bytes(of: [first]), JavaScriptCollation.bytes(of: [second]))
        #expect(
          Self.signum(got) == Self.keyOrder(first, second), "\(first.debugDescription) against \(second.debugDescription)")
      }
    }
  }

  /// Two strings' keys as one run of bytes order a pair as its first keys would, then its second: a sort by
  /// `createdOn` then id compares one run per row.
  @Test func one_run_of_two_keys_orders_pairs_by_the_first_key_then_the_second() {
    var generator = Seeded(state: 20_261_203)
    let alphabet = Array("aAbZ0 -_.\u{E9}\u{65E5}\u{9E}\u{9F}").map(String.init)
    let strings =
      ["", "a", "A", "ab", "aB", "2026-11-24", "2026-11-24T"] + Self.edges
      + (0..<40).map { _ in
        (0..<Int.random(in: 0...4, using: &generator)).map { _ in alphabet.randomElement(using: &generator)! }.joined()
      }
    let pairs = strings.flatMap { first in strings.prefix(24).map { (first, $0) } }
    for (a1, a2) in pairs {
      for (b1, b2) in pairs.prefix(240) {
        let byFirst = Self.keyOrder(a1, b1)
        let wanted = byFirst != 0 ? byFirst : Self.keyOrder(a2, b2)
        let got = JavaScriptCollation.order(
          JavaScriptCollation.bytes(of: [a1, a2]), JavaScriptCollation.bytes(of: [b1, b2]))
        #expect(Self.signum(got) == wanted, "(\(a1.debugDescription), \(a2)) against (\(b1.debugDescription), \(b2))")
      }
    }
    // The sample above meets only a few of the edges on its second side: every ordered pair of the edge strings
    // against every other, each run of bytes made once.
    let edgePairs = Self.edges.flatMap { first in Self.edges.map { (first, $0) } }
    let runs = edgePairs.map { JavaScriptCollation.bytes(of: [$0.0, $0.1]) }
    for (a, (a1, a2)) in edgePairs.enumerated() {
      for (b, (b1, b2)) in edgePairs.enumerated() {
        let byFirst = Self.keyOrder(a1, b1)
        let wanted = byFirst != 0 ? byFirst : Self.keyOrder(a2, b2)
        let got = Self.signum(JavaScriptCollation.order(runs[a], runs[b]))
        if got != wanted {
          Issue.record(
            "(\(a1.debugDescription), \(a2.debugDescription)) against (\(b1.debugDescription), \(b2.debugDescription))")
        }
      }
    }
  }
}
