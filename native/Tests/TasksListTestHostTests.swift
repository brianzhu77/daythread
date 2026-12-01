import DaythreadUI
import Foundation
import Testing
import UIKit

@testable import Daythread

// The host exists only in a Debug build: a Release test build compiles without this suite.
#if DEBUG
/// The Tasks list's test host is taken only from a launch argument, and then before the model is made.
@MainActor
@Suite(.serialized) struct TasksListTestHostTests {
  @Test func the_launch_is_the_host_only_when_the_argument_says_yes() {
    #expect(AppDelegate.launch(arguments: ["DaythreadTasksListTestHost": "YES"]) == .tasksListTestHost)
    #expect(AppDelegate.launch(arguments: ["DaythreadTasksListTestHost": "NO"]) == .app)
    #expect(AppDelegate.launch(arguments: ["DaythreadStoreName": "test-1"]) == .app)
    #expect(AppDelegate.launch(arguments: [:]) == .app)
  }

  @Test func a_stored_default_does_not_turn_the_host_on() {
    let key = "DaythreadTasksListTestHost"
    UserDefaults.standard.set(true, forKey: key)
    defer { UserDefaults.standard.removeObject(forKey: key) }
    #expect(!TasksListTestHost.isOn)
    #expect(UserDefaults.standard.bool(forKey: key), "the default is there to be ignored")
  }

  @Test func the_app_hosting_these_tests_is_the_app() throws {
    let app = try #require(UIApplication.shared.delegate as? AppDelegate)
    #expect(app.launch == .app)
  }
}
#endif
