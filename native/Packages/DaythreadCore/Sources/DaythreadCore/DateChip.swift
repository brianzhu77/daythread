/// A date chip as the web's editor makes one (`src/domain/date-chip.ts`).
public enum DateChip {
  /// `{"type":"dateMention","props":{"eventId":…,"date":…,"time":…}}`, keys in that order, `time` `""` for none.
  public static func make(date: LocalDate, time: String?, eventId: String) -> JSONValue {
    let props: JSONObject = ["eventId": .string(eventId), "date": .string(date.value), "time": .string(time ?? "")]
    return .object(["type": .string("dateMention"), "props": .object(props)])
  }

  /// The web's `chipTail`: the words the reading did not use (`rest`), after a space unless they start with one; with
  /// none, a space unless `next` (the character after the query, nil at the line's end) is white space.
  public static func tail(rest: String, next: Unicode.Scalar?) -> String {
    if let first = rest.unicodeScalars.first { return JavaScriptSpace.contains(first) ? rest : " " + rest }
    return next.map(JavaScriptSpace.contains) == true ? "" : " "
  }
}
