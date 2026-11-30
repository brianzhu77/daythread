import DaythreadCore
import Foundation

/// §13.6 and 1d.2b's Corrections: whether today's suggestions wait while he types. A value; the wait itself (a task
/// sleeping on the injected `holdSleep`) is the screen's, which cancels it whenever `held` is false after a call.
struct SuggestionHold: Equatable {
  /// §13.6, the web's `HOLD_MS`; `DayViewController.holdAfterTyping` reads it.
  static let after: TimeInterval = 3
  /// The visit to today a hold belongs to: the today and account it was drawn under.
  struct Visit: Equatable {
    let day: LocalDate
    let owner: String?
  }
  /// What a draw may hand: everything, or (held) nothing of the draft but `N more open` when it was on screen as the
  /// hold began.
  enum Answer: Equatable { case everything, held(keepingMoreOpen: Bool) }

  /// When he last typed in a line: the only thing a keystroke does here.
  private(set) var lastTyped: Date?
  /// Nil until today's live page is drawn in this visit.
  private(set) var visit: Visit?
  /// Today's suggestions were let through in this visit; stays while suggestions stand, so a draft replaced while
  /// shown is not held again.
  private(set) var revealed = false
  private(set) var held = false
  /// `N more open` was drawn when the hold began: it stays drawn, and only the suggestions wait.
  private(set) var keepsMoreOpen = false
  /// `Show` or the wait came while the list could not draw: the hold ends at the next draw, so that the line and what
  /// `Show` does never disagree with what the list draws.
  private(set) var releaseDue = false

  /// The one thing a keystroke does.
  mutating func typed(at now: Date) {
    lastTyped = now
  }

  /// The one place the hold is decided, when a state is drawn (never on a key), so the line and the rows cannot
  /// disagree. `began`: a hold began here, and the screen starts the wait.
  ///
  /// `ready`: the draft has open suggestions, whether or not his typing left a place for each of them now;
  /// `placesSuggestions`: at least one of them is placed on the page now.
  mutating func draw(ready: Bool, placesSuggestions: Bool, moreOpenOnScreen: Bool, visit: Visit, now: Date)
    -> (answer: Answer, began: Bool)
  {
    let firstDraw = self.visit == nil
    if !ready {
      // The web forgets its `revealed` when nothing is ready; not when what is ready cannot be placed for one state.
      forget()
    }
    self.visit = visit
    // A hold whose time has passed, or whose release waited for this draw (the merge, or its hand-over), ends here.
    if held && (releaseDue || left(now: now) <= 0) { end() }
    // Something is ready but none can be placed: a hold the fold did not arrive before still keeps it back, as the
    // line says `Suggestions ready`.
    guard placesSuggestions else { return (answer, false) }
    var began = false
    if !revealed && !held {
      // A page he came to with its draft stored shows it at once; suggestions that come while he types wait.
      if !firstDraw && left(now: now) > 0 {
        held = true
        // A fold already on screen is not taken away from under him for the suggestions' sake.
        keepsMoreOpen = moreOpenOnScreen
        began = true
      } else {
        revealed = true
      }
    }
    return (answer, began)
  }

  /// The seconds still to wait since his last key; zero or less once `after` passed. A clock gone back counts his last
  /// key as `now`.
  mutating func left(now: Date) -> TimeInterval {
    guard let typed = lastTyped else { return 0 }
    // A clock gone back puts his last key in the future: it counts as typed now, so a hold lasts 3 seconds at most.
    if now < typed { lastTyped = now }
    return Self.after - now.timeIntervalSince(lastTyped ?? now)
  }

  /// `Show`, or the wait ran out. True: draw now (the hold ended). False: not held, or the list cannot draw now and the
  /// release is due at the next draw.
  mutating func release(listCanDrawNow: Bool) -> Bool {
    guard held else { return false }
    guard listCanDrawNow else {
      releaseDue = true
      return false
    }
    end()
    return true
  }

  /// Back from the background: true when a hold of this today's visit has run out (the screen then releases it). The
  /// wait does not run while the app is suspended; on another today the next draw forgets the hold instead.
  mutating func cameBack(now: Date, today: LocalDate) -> Bool {
    held && visit?.day == today && left(now: now) <= 0
  }

  /// The visit is over (no copy shown, another day drawn, today moved on, the account changed): the hold is forgotten
  /// and true is answered (the screen then folds `N more open`). `day` nil: no copy is shown.
  mutating func visitEnded(drawing day: LocalDate?, today: LocalDate, owner: String?) -> Bool {
    guard let visit, day != today || visit.day != today || visit.owner != owner else { return false }
    forget()
    return true
  }

  /// The hold and what it let through belong to one visit to today; the next starts afresh.
  mutating func forget() {
    revealed = false
    held = false
    keepsMoreOpen = false
    releaseDue = false
    visit = nil
  }

  private var answer: Answer { held ? .held(keepingMoreOpen: keepsMoreOpen) : .everything }

  /// The suggestions are let through from here on, on this visit.
  private mutating func end() {
    held = false
    revealed = true
    keepsMoreOpen = false
    releaseDue = false
  }
}
