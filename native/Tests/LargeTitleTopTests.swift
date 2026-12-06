import Testing
import UIKit

@testable import DaythreadUI

/// A screen of sixty rows under a large title, in its navigation controller, in a phone-wide window.
@MainActor
private struct TitledList {
  let window: UIWindow
  let navigation: UINavigationController
  let host = UIViewController()
  let collectionView: UICollectionView
  let dataSource: UICollectionViewDiffableDataSource<Int, Int>

  init() throws {
    let layout = UICollectionViewCompositionalLayout.list(using: .init(appearance: .plain))
    collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
    let registration = UICollectionView.CellRegistration<UICollectionViewListCell, Int> { cell, _, number in
      var content = cell.defaultContentConfiguration()
      content.text = "Row \(number)"
      cell.contentConfiguration = content
    }
    dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { list, indexPath, number in
      list.dequeueConfiguredReusableCell(using: registration, for: indexPath, item: number)
    }
    var snapshot = NSDiffableDataSourceSnapshot<Int, Int>()
    snapshot.appendSections([0])
    snapshot.appendItems(Array(0..<60))
    dataSource.apply(snapshot, animatingDifferences: false)

    host.title = "Top"
    host.navigationItem.largeTitleDisplayMode = .always
    collectionView.frame = host.view.bounds
    collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    host.view.addSubview(collectionView)
    host.setContentScrollView(collectionView)
    navigation = UINavigationController(rootViewController: host)
    navigation.navigationBar.prefersLargeTitles = true
    window = try testWindow(width: 402)
    window.rootViewController = navigation
    window.makeKeyAndVisible()
    window.layoutIfNeeded()
  }
}

@MainActor
struct LargeTitleTopTests {
  @Test func the_top_is_the_inset_plus_what_the_bar_would_grow_by() async throws {
    let titled = try TitledList()
    let collectionView = titled.collectionView
    collectionView.setContentOffset(CGPoint(x: 0, y: 300), animated: false)
    titled.window.layoutIfNeeded()

    let bar = titled.navigation.navigationBar
    let expanded = bar.sizeThatFits(CGSize(width: bar.bounds.width, height: .greatestFiniteMagnitude)).height
    let expected = collectionView.adjustedContentInset.top + max(0, expanded - bar.frame.height)
    #expect(titled.host.largeTitleTop(of: collectionView) == expected)
    // The scroll collapsed the title: the top with it expanded is not the inset as it is.
    #expect(expected > collectionView.adjustedContentInset.top)

    titled.host.scrollToLargeTitleTop(collectionView, animated: false)
    // Where it was sent, in the same turn: past the collapsed inset, by what the bar would grow by.
    #expect(collectionView.contentOffset.y <= -expected + 0.5)
    // At or past its top: a hosted window on CI does not always grow the title back, so no bar height is compared.
    try await soon {
      titled.window.layoutIfNeeded()
      return collectionView.contentOffset.y <= -collectionView.adjustedContentInset.top + 0.5
    }
    titled.window.isHidden = true
  }
}
