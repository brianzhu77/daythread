#if canImport(UIKit)
  import DaythreadCore
  import UIKit

  /// The system's calendar for a day, as the day screen opens it everywhere: a popover from `anchor` on a wide screen, a
  /// sheet on the phone at `DayPickerViewController.firstDetent(for:)`.
  @MainActor
  enum DayCalendar {
    enum Anchor {
      case view(UIView, CGRect)
      case item(any UIPopoverPresentationControllerSourceItem)
    }

    /// The picker with the workspace's written days, week start and zone, set up to be presented: the caller presents it.
    static func picker(
      selected: LocalDate?, notBefore: LocalDate?, in workspace: Workspace?, contentSize: UIContentSizeCategory,
      anchor: Anchor, onPick: @escaping (LocalDate) -> Void, onCancel: (() -> Void)? = nil
    ) -> DayPickerViewController {
      let picker = DayPickerViewController(
        selected: selected, notBefore: notBefore, written: workspace?.writtenDays() ?? [],
        weekStartsOnMonday: workspace?.weekStartsOnMonday ?? false,
        timezone: workspace?.timezone ?? TimeZone.current.identifier, onPick: onPick,
        onCancel: onCancel)
      picker.modalPresentationStyle = .popover
      if let popover = picker.popoverPresentationController {
        // The popover on a wide screen, the sheet it adapts to on the phone: each reports its own dismissal.
        popover.delegate = picker
        switch anchor {
        case .view(let view, let rect):
          popover.sourceView = view
          popover.sourceRect = rect
        case .item(let item):
          popover.sourceItem = item
        }
        // On the phone the popover becomes a sheet; the calendar needs about half the screen, not all of it.
        let sheet = popover.adaptiveSheetPresentationController
        sheet.delegate = picker
        sheet.detents = [.medium(), .large()]
        sheet.selectedDetentIdentifier = DayPickerViewController.firstDetent(for: contentSize)
      }
      return picker
    }
  }
#endif
