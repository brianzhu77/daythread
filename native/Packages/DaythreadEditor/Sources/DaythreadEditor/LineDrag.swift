#if canImport(UIKit)
  import UIKit

  /// The list's own drag and drop of lines (D69): each call is handed to the screen, which decides what a press holds,
  /// lifts it and drops it. Nothing here runs while no drag is out.
  @MainActor
  final class LineDrag: NSObject, UICollectionViewDragDelegate, UICollectionViewDropDelegate {
    weak var screen: DocumentViewController?

    init(_ screen: DocumentViewController) {
      self.screen = screen
    }

    // MARK: the drag

    func collectionView(
      _ collectionView: UICollectionView, itemsForBeginning session: UIDragSession, at indexPath: IndexPath
    ) -> [UIDragItem] {
      guard let screen, let held = screen.heldForLift(at: indexPath, point: session.location(in: collectionView))
      else { return [] }
      screen.beginHold(held, lifting: indexPath)
      // The item carries no words: only this list takes it (`canHandle`, and the session kept to the app).
      let item = UIDragItem(itemProvider: NSItemProvider())
      item.localObject = held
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

    func collectionView(_ collectionView: UICollectionView, dragSessionDidEnd session: UIDragSession) {
      screen?.endHold()
    }

    /// The system's own preview of the lifted cell (Correction 7).
    func collectionView(_ collectionView: UICollectionView, dragPreviewParametersForItemAt indexPath: IndexPath)
      -> UIDragPreviewParameters?
    { nil }

    // MARK: the drop

    func collectionView(_ collectionView: UICollectionView, canHandle session: UIDropSession) -> Bool {
      session.localDragSession != nil && screen?.heldIDs.isEmpty == false
    }

    func collectionView(
      _ collectionView: UICollectionView, dropSessionDidUpdate session: UIDropSession,
      withDestinationIndexPath destinationIndexPath: IndexPath?
    ) -> UICollectionViewDropProposal {
      // The rows' frames are read on each update (a search by halves after them) until they are cached.
      let y = Double(session.location(in: collectionView).y)
      let landing = screen?.landingRows(holding: screen?.heldIDs ?? []).landing(atY: y)
      // The line follows every update, the autoscroll's too, and is gone when there is no landing.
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
