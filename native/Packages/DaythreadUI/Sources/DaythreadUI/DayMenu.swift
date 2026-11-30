import DaythreadCore
import Foundation

#if canImport(UIKit)
  import UIKit
#endif

/// A menu of days (§14.4): its title, its days and `Pick date…`, each with its title, the name VoiceOver gives it and an
/// id; the day it was made for and the calendar's first day. One value for the notice's `Move to`, a suggestion's
/// `Another day` and `Not today`'s `Another day`.
struct DayMenu: Equatable, Sendable {
  enum Choice: Hashable, Sendable { case day(LocalDate), pick }

  struct Item: Equatable, Sendable, Identifiable {
    /// `DayGuests.ActionID.day(_:madeFor:)` / `.pickDay(madeFor:)`: `day:<date>` or `day:<date>@<made for>`, `pick` or
    /// `pick@<made for>`.
    let id: String
    let title: String
    let spokenName: String
    let choice: Choice
  }

  let title: String
  let items: [Item]
  /// The app's today when made; nil for `Not today`'s, whose `plan` reads today again itself.
  let madeFor: LocalDate?
  /// The calendar's first day; nil for `Not today`'s, whose calendar maker passes `notBefore: model.today` itself.
  let firstPickable: LocalDate?

  /// The draft's (§14.4): titled `label` (`DraftMove.label`, or `Move to`); `DraftMove.days(today:on:)` titled by
  /// `DayWords.shortLabel`, then `Pick date…`; ids carry `today`, the day the menu is made for.
  static func draftMove(label: String, today: LocalDate, on day: LocalDate) -> DayMenu {
    let days = DraftMove.days(today: today, on: day).map { date in
      Item(
        id: DayGuests.ActionID.day(date, madeFor: today), title: DayWords.shortLabel(date),
        spokenName: DraftMove.dayName(label: label, date: date), choice: .day(date))
    }
    let pick = Item(
      id: DayGuests.ActionID.pickDay(madeFor: today), title: DraftMove.pickDate,
      spokenName: DraftMove.anotherDayName(label: label), choice: .pick)
    return DayMenu(
      title: label, items: days + [pick], madeFor: today,
      firstPickable: DraftMove.pickerFirstDay(today: today, on: day))
  }

  /// `Not today`'s: the Core's group as it is (`Another day`, `Tomorrow · Fri 11/27` … `Pick date…`), each named by its
  /// title; `.move(d)` is `.day(d)`, `.pickDate` is `.pick`, any other action is left out.
  static func notToday(_ group: RowMenu.Group) -> DayMenu {
    let items = group.items.compactMap { item -> Item? in
      switch item.action {
      case .move(let date):
        Item(id: DayGuests.ActionID.day(date), title: item.title, spokenName: item.title, choice: .day(date))
      case .pickDate:
        Item(id: DayGuests.ActionID.pickDay(), title: item.title, spokenName: item.title, choice: .pick)
      default: nil
      }
    }
    return DayMenu(title: group.title ?? "", items: items, madeFor: nil, firstPickable: nil)
  }

  func item(_ id: String) -> Item? { items.first { $0.id == id } }
}

#if canImport(UIKit)
  extension DayMenu {
    /// A `UIMenu` titled `title`, one `UIAction` per item (titled, identified by the item's id), calling `choose`.
    func uiMenu(_ choose: @escaping @MainActor (Item) -> Void) -> UIMenu {
      UIMenu(
        title: title,
        children: items.map { item in
          UIAction(title: item.title, identifier: UIAction.Identifier(item.id)) { _ in choose(item) }
        })
    }
  }
#endif
