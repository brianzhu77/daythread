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

    /// Both levels as bytes that order as `<` does (see `bytes(primary:capitals:)`), compared by `memcmp`.
    fileprivate let bytes: [UInt8]

    /// -1, 0 or 1, as `<` and `==` answer, by one `memcmp` of the bytes: a sort's comparator that asks `!=` then `<`
    /// walks a long shared prefix, such as an id's `past-2026-11-`, up to four times, element by element, which a
    /// Debug build does slowly (96 ms of a 160 ms `Upcoming` with 2,910 rows on one date, even walked once).
    static func order(_ lhs: Key, _ rhs: Key) -> Int { JavaScriptCollation.order(lhs.bytes, rhs.bytes) }
  }

  /// The keys of `texts`, one after another, as one run of bytes: two runs order as comparing their keys in turn
  /// does, since keys with equal weights have bytes of equal length, so the next key starts at the same place in both.
  static func bytes(of texts: [String]) -> [UInt8] {
    var bytes: [UInt8] = []
    for text in texts { bytes += key(text).bytes }
    return bytes
  }

  /// -1, 0 or 1 by one `memcmp`, a shorter run first when it is a prefix of the other.
  static func order(_ lhs: [UInt8], _ rhs: [UInt8]) -> Int {
    lhs.withUnsafeBufferPointer { left in
      rhs.withUnsafeBufferPointer { right in
        let shared = min(left.count, right.count)
        let compared = shared == 0 ? 0 : memcmp(left.baseAddress!, right.baseAddress!, shared)
        if compared != 0 { return compared < 0 ? -1 : 1 }
        return left.count == right.count ? 0 : left.count < right.count ? -1 : 1
      }
    }
  }

  /// Each weight plus one as a byte, or 0xFF and its three bytes when it is 254 or more (every weight is under 2^24);
  /// then a 0; then each capital flag. A shorter primary meets the 0 where a longer one has a weight of at least 1, so
  /// a prefix sorts first; equal primaries reach the capitals at the same place.
  private static func bytes(primary: [Int], capitals: [Int]) -> [UInt8] {
    var bytes: [UInt8] = []
    bytes.reserveCapacity(primary.count * 2 + 1)
    for weight in primary {
      if weight + 1 < 0xFF {
        bytes.append(UInt8(weight + 1))
      } else {
        bytes += [0xFF, UInt8(weight >> 16 & 0xFF), UInt8(weight >> 8 & 0xFF), UInt8(weight & 0xFF)]
      }
    }
    bytes.append(0)
    bytes += capitals.map(UInt8.init)
    return bytes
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
    return Key(primary: primary, capitals: capitals, bytes: bytes(primary: primary, capitals: capitals))
  }

  static func compare(_ a: String, _ b: String) -> ComparisonResult {
    let (first, second) = (key(a), key(b))
    return first == second ? .orderedSame : first < second ? .orderedAscending : .orderedDescending
  }
}
