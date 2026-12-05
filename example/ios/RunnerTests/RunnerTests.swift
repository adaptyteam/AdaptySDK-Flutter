import AdaptyPlugin
import Flutter
import UIKit
import XCTest

@testable import adapty_flutter

/// The embedded flow view of the plugin, without the Flutter engine: the test holds the platform view as the engine
/// does and releases it as the engine does when the widget is removed.
@MainActor
final class RunnerTests: XCTestCase {
  /// A platform view released before its flow loaded is freed together with its root view, and sends nothing for its
  /// view. It covers the capture and the guard of a failed load. The guard after the load (no build, no
  /// `flowViewDidAppear`) needs a loaded configuration, which only the native SDK can make, so the device case checks
  /// it.
  func testReleasedFlowViewIsFreedAndSendsNothing() async throws {
    let handler = RecordingEventHandler()
    weak var released: AdaptyPaywallNativeView?
    weak var releasedRoot: UIView?
    autoreleasepool {
      let view = AdaptyPaywallNativeView(
        frame: .zero, viewIdentifier: 1, arguments: nil, binaryMessenger: nil, eventHandler: handler)
      released = view
      releasedRoot = view.view()
    }

    XCTAssertNil(released, "the load holds the released platform view")
    XCTAssertNil(releasedRoot, "the load holds the released root view")

    // The load of a live view started after the released one on the same actor, so its event shows that the released
    // load has had its turn.
    let control = RecordingEventHandler()
    let live = AdaptyPaywallNativeView(
      frame: .zero, viewIdentifier: 2, arguments: nil, binaryMessenger: nil, eventHandler: control)
    let arrived = await waitUntil { control.eventIds == ["flow_view_did_receive_error"] }
    XCTAssertTrue(arrived, "the control view did not report its load error")
    XCTAssertEqual(handler.eventIds, [], "an event was sent for a released platform view")
    withExtendedLifetime(live) {}
  }

  /// A platform view that stays alive still reports the failure of its load, here the missing creation params.
  func testLiveFlowViewStillReportsItsLoadError() async throws {
    let handler = RecordingEventHandler()
    let view = AdaptyPaywallNativeView(
      frame: .zero, viewIdentifier: 3, arguments: nil, binaryMessenger: nil, eventHandler: handler)

    let arrived = await waitUntil { handler.eventIds == ["flow_view_did_receive_error"] }
    XCTAssertTrue(arrived, "no load error arrived, got \(handler.eventIds)")
    withExtendedLifetime(view) {}
  }

  /// Polls `condition` on the main actor until it holds or `timeout` seconds pass.
  private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
      if Date() > deadline { return false }
      try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return true
  }
}

/// Records the ids of the events the plugin sends.
private final class RecordingEventHandler: EventHandler, @unchecked Sendable {
  private let lock = NSLock()
  private var ids: [String] = []

  var eventIds: [String] { lock.withLock { ids } }

  func handle(event: AdaptyPluginEvent) {
    lock.withLock { ids.append(event.id) }
  }
}
