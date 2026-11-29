/// `N more open`'s words (`draft-words.ts`): the fold of the to-dos today's draft lists but does not place, its rows'
/// `plus`, and that button's notice.
public enum DraftMoreOpen {
  /// `moreOpenWords`: `3 more open`.
  public static func words(_ count: Int) -> String { "\(count) more open" }
  /// `addOpenLabel`: `Add Fix the bike to today`.
  public static func addLabel(_ title: String) -> String { "Add \(title) to today" }
  /// The row's custom action (the web's button `title`).
  public static let addToday = "Add to today"
  public static let added = "Added"
}
