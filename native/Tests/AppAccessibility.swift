import Darwin
import Testing
import UIKit

/// The app's accessibility read, and turned on or off as an assistive technology turns it on (the system's
/// `_AXSApplicationAccessibilityEnabled` and `_AXSApplicationAccessibilitySetEnabled`, read from `libAccessibility` at
/// run time): test code only.
@MainActor
struct AppAccessibility {
  private typealias Read = @convention(c) () -> Bool
  private typealias Enable = @convention(c) (Bool) -> Void
  private let read: Read
  private let enable: Enable

  init() throws {
    let library = try #require(dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW), "libAccessibility")
    let reader = try #require(dlsym(library, "_AXSApplicationAccessibilityEnabled"), "its reading")
    let switcher = try #require(dlsym(library, "_AXSApplicationAccessibilitySetEnabled"), "its switch")
    read = unsafeBitCast(reader, to: Read.self)
    enable = unsafeBitCast(switcher, to: Enable.self)
  }

  var isOn: Bool { read() }

  func set(_ on: Bool) { enable(on) }
}

/// What VoiceOver is handed under `object`, in order, walked as VoiceOver walks a container: an element ends the walk;
/// a container's listed elements, its counted ones, or a view's subviews. Test code only.
@MainActor
func accessibilityElements(in object: NSObject) -> [NSObject] {
  if let view = object as? UIView, view.isHidden { return [] }
  if object.accessibilityElementsHidden { return [] }
  if object.isAccessibilityElement { return [object] }
  var children: [NSObject] = []
  if let listed = object.accessibilityElements as? [NSObject] {
    children = listed
  } else {
    let count = object.accessibilityElementCount()
    if count != NSNotFound, count > 0 {
      children = (0..<count).compactMap { object.accessibilityElement(at: $0) as? NSObject }
    } else if let view = object as? UIView {
      children = view.subviews
    }
  }
  return children.flatMap { accessibilityElements(in: $0) }
}
