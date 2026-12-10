#if canImport(UIKit)
  import UIKit

  /// The list's own drag and drop of lines (D69): each call is handed to the screen, which decides what a press holds,
  /// lifts it and drops it. Nothing here runs while no drag is out.
  ///
  /// A long press let go without moving asks for the lift's items and begins no session, and ends none (measured:
  /// `itemsForBeginning`, the cell lifting, the cell back to none; no `dragSessionWillBegin`, no `dragSessionDidEnd`).
  /// So what is held is set when the session begins and cleared when it ends, a pair that always comes together; the
  /// press itself only gets the page ready to be moved.
  @MainActor
  final class LineDrag: NSObject, UICollectionViewDragDelegate, UICollectionViewDropDelegate {
    /// What the list's lift holds, carried by its one drag item.
    final class HeldLines: NSObject {
      let ids: [String]
      /// The row the press lifted, read before anything was committed.
      let lifted: ListItem?

      init(ids: [String], lifted: ListItem?) {
        self.ids = ids
        self.lifted = lifted
      }
    }

    weak var screen: DocumentViewController?
    /// The drag session the list lifted, from its beginning to its end.
    private var liftedSession: (any UIDragSession)?

    init(_ screen: DocumentViewController) {
      self.screen = screen
    }

    /// Whether a drop session's local drag is the list's own lift: the session lifted, its one item holding what is
    /// held now (ids by code units).
    static func isOwnLift(_ local: AnyObject?, lifted: AnyObject?, objects: [Any?], held: [String]) -> Bool {
      guard let local, let lifted, local === lifted, !held.isEmpty, objects.count == 1,
        let holding = objects[0] as? HeldLines, holding.ids.count == held.count
      else { return false }
      return zip(holding.ids, held).allSatisfy { $0.utf16.elementsEqual($1.utf16) }
    }

    // MARK: the drag

    func collectionView(
      _ collectionView: UICollectionView, itemsForBeginning session: UIDragSession, at indexPath: IndexPath
    ) -> [UIDragItem] {
      guard let screen, let held = screen.heldForLift(at: indexPath, point: session.location(in: collectionView))
      else { return [] }
      let lifted = screen.prepareLift(at: indexPath)
      // The item carries no words: only this list takes it (`canHandle`, and the session kept to the app).
      let item = UIDragItem(itemProvider: NSItemProvider())
      item.localObject = HeldLines(ids: held, lifted: lifted)
      return [item]
    }

    func collectionView(
      _ collectionView: UICollectionView, itemsForAddingTo session: UIDragSession, at indexPath: IndexPath,
      point: CGPoint
    ) -> [UIDragItem] { [] }

    func collectionView(
      _ collectionView: UICollectionView, dragSessionIsRestrictedToDraggingApplication session: UIDragSession
    ) -> Bool { true }

    func collectionView(_ collectionView: UICollectionView, dragSessionAllowsMoveOperation session: UIDragSession)
      -> Bool
    { true }

    func collectionView(_ collectionView: UICollectionView, dragSessionWillBegin session: UIDragSession) {
      guard let holding = session.items.first?.localObject as? HeldLines else { return }
      liftedSession = session
      screen?.beginHold(holding.ids, lifting: holding.lifted)
    }

    func collectionView(_ collectionView: UICollectionView, dragSessionDidEnd session: UIDragSession) {
      liftedSession = nil
      screen?.endHold()
    }

    /// The system's own preview of the lifted cell (Correction 7).
    func collectionView(_ collectionView: UICollectionView, dragPreviewParametersForItemAt indexPath: IndexPath)
      -> UIDragPreviewParameters?
    { nil }

    // MARK: the drop

    func collectionView(_ collectionView: UICollectionView, canHandle session: UIDropSession) -> Bool {
      let local = session.localDragSession
      return Self.isOwnLift(
        local, lifted: liftedSession, objects: local?.items.map(\.localObject) ?? [], held: screen?.heldIDs ?? [])
    }

    func collectionView(
      _ collectionView: UICollectionView, dropSessionDidUpdate session: UIDropSession,
      withDestinationIndexPath destinationIndexPath: IndexPath?
    ) -> UICollectionViewDropProposal {
      // The rows' frames are read on each update (a search by halves after them) until they are cached.
      let y = Double(session.location(in: collectionView).y)
      // Only while a lift that really began is held; the line follows every update, the autoscroll's too, and is gone
      // when there is no landing.
      let held = screen?.heldIDs ?? []
      let landing = held.isEmpty ? nil : screen?.landingRows(holding: held).landing(atY: y)
      screen?.showDropLine(landing)
      guard screen != nil, landing != nil else { return UICollectionViewDropProposal(operation: .cancel) }
      // `.unspecified`: no gap opens between rows (D71), and the system still scrolls the list at its edges.
      return UICollectionViewDropProposal(operation: .move, intent: .unspecified)
    }

    func collectionView(_ collectionView: UICollectionView, dropSessionDidExit session: UIDropSession) {
      screen?.showDropLine(nil)
    }

    func collectionView(_ collectionView: UICollectionView, dropSessionDidEnd session: UIDropSession) {
      screen?.showDropLine(nil)
    }

    func collectionView(_ collectionView: UICollectionView, performDropWith coordinator: UICollectionViewDropCoordinator) {
      guard let screen, let item = coordinator.items.first,
        let indexPath = screen.dropHeld(atY: coordinator.session.location(in: collectionView).y)
      else { return }  // D93: refused in silence, the system's cancel.
      coordinator.drop(item.dragItem, toItemAt: indexPath)
    }
  }
#endif
