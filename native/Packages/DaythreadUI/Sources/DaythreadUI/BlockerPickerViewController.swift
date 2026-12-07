#if canImport(UIKit)
  import DaythreadCore
  import UIKit

  /// The blocker picker's root (§17.6): `Blocked by` over the to-do's words, one plain bar button `Done` (D38, as the
  /// editor's), a search field stacked under the title, and a plain list of the options, which redraws only as the
  /// model answers. A UIKit list, not SwiftUI's: it is long and filtered as he types (`native-app.md` §4).
  final class BlockerPickerViewController: UIViewController, UISearchResultsUpdating, UICollectionViewDataSource,
    UICollectionViewDelegate
  {
    /// The size in the popover at regular width, the repeat editor's (§17.5). Set on this controller, not on its
    /// navigation controller: UIKit adds the bar's height to the navigation controller's own.
    static let popoverSize = CGSize(width: 320, height: 480)

    let model: BlockerPickerModel
    let list: UICollectionView
    var onDone: (() -> Void)?
    /// From the first `viewDidAppear` (tests: what the keyboard rule runs after).
    private(set) var hasAppeared = false
    private let searchController = UISearchController(searchResultsController: nil)
    /// Made in `init`: UIKit refuses a registration made while it asks for a cell.
    private var rowRegistration: UICollectionView.CellRegistration<UICollectionViewListCell, Int>?

    init(model: BlockerPickerModel, subtitle: String) {
      self.model = model
      list = UICollectionView(
        frame: .zero, collectionViewLayout: UICollectionViewCompositionalLayout.list(using: .init(appearance: .plain)))
      super.init(nibName: nil, bundle: nil)
      rowRegistration = UICollectionView.CellRegistration { [weak self] cell, _, row in
        self?.configure(cell, row: row)
      }
      // A reading may be shown before the view loads.
      list.dataSource = self
      list.delegate = self
      preferredContentSize = Self.popoverSize
      title = BlockerPicker.title
      navigationItem.subtitle = subtitle
      navigationItem.largeTitleDisplayMode = .never
      navigationItem.rightBarButtonItem = UIBarButtonItem(
        title: BlockerPicker.done, style: .plain, target: self, action: #selector(doneTapped))
      searchController.searchResultsUpdater = self
      // The title, the subtitle and `Done` stay reachable while he searches, over the list itself.
      searchController.obscuresBackgroundDuringPresentation = false
      searchController.hidesNavigationBarDuringPresentation = false
      searchController.searchBar.placeholder = BlockerPicker.search
      searchController.searchBar.searchTextField.accessibilityLabel = BlockerPicker.searchLabel
      navigationItem.searchController = searchController
      navigationItem.preferredSearchBarPlacement = .stacked
      navigationItem.hidesSearchBarWhenScrolling = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
      super.viewDidLoad()
      view.backgroundColor = .systemBackground
      list.frame = view.bounds
      list.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      view.addSubview(list)
      setContentScrollView(list)
      showEmpty()
    }

    /// At regular width the field takes the keyboard once the popover is up; at compact width nothing focuses it, so
    /// the sheet opens on the list (Questions 13).
    override func viewDidAppear(_ animated: Bool) {
      super.viewDidAppear(animated)
      hasAppeared = true
      guard traitCollection.horizontalSizeClass == .regular else { return }
      searchController.isActive = true
      searchController.searchBar.becomeFirstResponder()
    }

    /// A reading of the to-do: handed to the model, then drawn as it answers.
    func show(_ value: BlockerPicker.Value) {
      navigationItem.subtitle = value.title
      redraw(model.show(value))
    }

    // MARK: Search

    func updateSearchResults(for searchController: UISearchController) {
      redraw(model.search(searchController.searchBar.text ?? ""))
    }

    // MARK: The list

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
      model.matches.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell
    {
      // Set in `init`, before anything can ask for a cell.
      collectionView.dequeueConfiguredReusableCell(using: rowRegistration!, for: indexPath, item: indexPath.item)
    }

    func collectionView(_ collectionView: UICollectionView, shouldHighlightItemAt indexPath: IndexPath) -> Bool {
      isAvailable(indexPath.item)
    }

    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
      isAvailable(indexPath.item)
    }

    /// The check is the row's state, not the list's selection: deselected at once.
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
      collectionView.deselectItem(at: indexPath, animated: false)
      redraw(model.tap(indexPath.item))
    }

    private func option(at row: Int) -> BlockerPicker.Option? {
      guard let value = model.value, model.matches.indices.contains(row) else { return nil }
      return value.options[model.matches[row]]
    }

    private func isAvailable(_ row: Int) -> Bool { option(at: row)?.why == nil }

    private func configure(_ cell: UICollectionViewListCell, row: Int) {
      guard let option = option(at: row) else { return }
      var content = UIListContentConfiguration.valueCell()
      content.text = option.words
      content.secondaryText = option.why
      if option.why != nil {
        content.textProperties.color = .tertiaryLabel
        content.secondaryTextProperties.color = .tertiaryLabel
      }
      cell.contentConfiguration = content
      let picked = model.isPicked(option)
      cell.accessories = picked ? [.checkmark()] : []
      if picked {
        cell.accessibilityTraits.insert(.selected)
      } else {
        cell.accessibilityTraits.remove(.selected)
      }
    }

    private func redraw(_ redraw: BlockerPickerModel.Redraw) {
      switch redraw {
      case .nothing:
        break
      case .reload:
        list.reloadData()
        clampOffset()
      case .reconfigure(let ids):
        let wanted = Set(ids.map { Array($0.utf16) })
        let paths = list.indexPathsForVisibleItems.filter { path in
          option(at: path.item).map { wanted.contains(Array($0.taskId.utf16)) } ?? false
        }
        if !paths.isEmpty { list.reconfigureItems(at: paths) }
      }
      showEmpty()
    }

    /// After a reload the list may be shorter than where it was scrolled: kept within its new content.
    private func clampOffset() {
      guard isViewLoaded else { return }
      list.layoutIfNeeded()
      let top = -list.adjustedContentInset.top
      let lowest = list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height
      let clamped = max(top, min(list.contentOffset.y, lowest))
      if clamped != list.contentOffset.y { list.contentOffset.y = clamped }
    }

    /// `No options yet` when the reading offers nothing and no query is typed; a query with no match is an empty list.
    private func showEmpty() {
      guard let value = model.value, value.options.isEmpty, model.query.isEmpty else {
        if contentUnavailableConfiguration != nil { contentUnavailableConfiguration = nil }
        return
      }
      var empty = UIContentUnavailableConfiguration.empty()
      empty.secondaryText = BlockerPicker.noOptions
      contentUnavailableConfiguration = empty
    }

    @objc private func doneTapped() { onDone?() }
  }
#endif
