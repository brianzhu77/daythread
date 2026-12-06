import Darwin
import Testing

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
