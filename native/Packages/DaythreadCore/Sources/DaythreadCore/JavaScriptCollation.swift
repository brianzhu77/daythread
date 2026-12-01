import Foundation

/// `String.prototype.localeCompare` with `en-US`, for the printable ASCII characters (`tasks/collation.json`); a string
/// holding any other character falls back to code units (JavaScript's `<`), a recorded difference from ICU, which
/// would order an accented letter beside its base letter. Ids and `createdOn` stamps the server makes are ASCII.
enum JavaScriptCollation {
  /// The 95 printable ASCII characters in the web's order; a letter's capital follows its small letter. Written from
  /// the fixture's `order`, which the tests compare against.
  private static let order = " _-,;:!?.'\"()[]{}@*/\\&#%`^+<=>|~$0123456789aAbBcCdDeEfFgGhHiIjJkKlLmMnNoOpPqQrRsStTuUvVwWxXyYzZ"

  /// By character: its primary weight (a letter and its capital share one) and whether it is a capital.
  private static let weights: [Character: (primary: Int, capital: Bool)] = {
    var table: [Character: (primary: Int, capital: Bool)] = [:]
    var primary = -1
    for character in order {
      let capital = character.isUppercase
      if !capital { primary += 1 }
      table[character] = (primary, capital)
    }
    return table
  }()

  static func compare(_ a: String, _ b: String) -> ComparisonResult {
    let left = Array(a), right = Array(b)
    guard let first = weighed(left), let second = weighed(right) else { return byCodeUnits(a, b) }
    // Primary weights first, the shorter string first when one leads the other; capitals only break a tie.
    for (x, y) in zip(first, second) where x.primary != y.primary {
      return x.primary < y.primary ? .orderedAscending : .orderedDescending
    }
    if first.count != second.count { return first.count < second.count ? .orderedAscending : .orderedDescending }
    for (x, y) in zip(first, second) where x.capital != y.capital {
      return x.capital ? .orderedDescending : .orderedAscending
    }
    return .orderedSame
  }

  private static func weighed(_ characters: [Character]) -> [(primary: Int, capital: Bool)]? {
    var found: [(primary: Int, capital: Bool)] = []
    for character in characters {
      guard let weight = weights[character] else { return nil }
      found.append(weight)
    }
    return found
  }

  private static func byCodeUnits(_ a: String, _ b: String) -> ComparisonResult {
    for (x, y) in zip(a.utf16, b.utf16) where x != y { return x < y ? .orderedAscending : .orderedDescending }
    let (x, y) = (a.utf16.count, b.utf16.count)
    return x == y ? .orderedSame : x < y ? .orderedAscending : .orderedDescending
  }
}
