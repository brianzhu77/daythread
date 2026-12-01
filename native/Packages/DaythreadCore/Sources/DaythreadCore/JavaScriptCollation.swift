import Foundation

/// `String.prototype.localeCompare` with `en-US`, for the printable ASCII characters (`tasks/collation.json`). One rule
/// orders every string, so the order is total. The known difference from the web: ICU sorts a character outside those
/// 95 by its own letter or symbol weight (an accented `é` beside `e`), where here each such character, by Unicode
/// scalar value, sorts after every ASCII character, with no case difference. Ids and `createdOn` stamps the server
/// makes are ASCII, so no case reaches it.
enum JavaScriptCollation {
  /// A string's place in the order, worked out once so a sort compares keys instead of working each string out again.
  struct Key: Comparable, Sendable {
    /// One weight per Unicode scalar; a letter and its capital share one.
    fileprivate let primary: [Int]
    /// Per scalar, whether it is a capital: the tie-break, left to right, a small letter first.
    fileprivate let capitals: [Int]

    static func < (lhs: Key, rhs: Key) -> Bool {
      // Arrays compare element by element and a prefix first, which is the rule for both levels.
      if lhs.primary != rhs.primary { return lhs.primary.lexicographicallyPrecedes(rhs.primary) }
      return lhs.capitals.lexicographicallyPrecedes(rhs.capitals)
    }
  }

  /// The 95 printable ASCII characters in the web's order; a letter's capital follows its small letter. Written from
  /// the fixture's `order`, which the tests compare against.
  private static let order = " _-,;:!?.'\"()[]{}@*/\\&#%`^+<=>|~$0123456789aAbBcCdDeEfFgGhHiIjJkKlLmMnNoOpPqQrRsStTuUvVwWxXyYzZ"

  private static let weights: [Unicode.Scalar: (primary: Int, capital: Bool)] = {
    var table: [Unicode.Scalar: (primary: Int, capital: Bool)] = [:]
    var primary = -1
    for scalar in order.unicodeScalars {
      let capital = ("A"..."Z").contains(scalar)
      if !capital { primary += 1 }
      table[scalar] = (primary, capital)
    }
    return table
  }()

  /// Above every weight of the table.
  private static let beyondAscii = order.unicodeScalars.count

  static func key(_ text: String) -> Key {
    var primary: [Int] = []
    var capitals: [Int] = []
    for scalar in text.unicodeScalars {
      let weight = weights[scalar] ?? (beyondAscii + Int(scalar.value), false)
      primary.append(weight.primary)
      capitals.append(weight.capital ? 1 : 0)
    }
    return Key(primary: primary, capitals: capitals)
  }

  static func compare(_ a: String, _ b: String) -> ComparisonResult {
    let (first, second) = (key(a), key(b))
    return first == second ? .orderedSame : first < second ? .orderedAscending : .orderedDescending
  }
}
