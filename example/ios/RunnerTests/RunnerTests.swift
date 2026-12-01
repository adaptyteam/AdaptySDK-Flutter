import AdaptyPlugin
import Flutter
import UIKit
import XCTest

@testable import adapty_flutter

/// The embedded flow view of the plugin, without the Flutter engine: the test holds the platform view as the engine
/// does and releases it as the engine does when the widget is removed.
@MainActor
final class RunnerTests: XCTestCase {
  /// A platform view released before its flow loaded is freed and sends nothing for its view. It covers the capture and the
  /// guard of a failed load. The guard after the load (no build, no `flowViewDidAppear`) needs a loaded configuration
  /// and is checked by the device case.
  func testReleasedFlowViewIsFreedAndSendsNothing() async throws {
    let handler = RecordingEventHandler()
    weak var released: AdaptyPaywallNativeView?
    autoreleasepool {
      let view = AdaptyPaywallNativeView(
        frame: .zero, viewIdentifier: 1, arguments: nil, binaryMessenger: nil, eventHandler: handler)
      released = view
    }

    XCTAssertNil(released, "the load holds the released platform view")
    try await Task.sleep(nanoseconds: 300_000_000)
    XCTAssertEqual(handler.eventIds, [], "an event was sent for a released platform view")
  }

  /// A platform view that stays alive still reports the failure of its load, here the missing creation params.
  func testLiveFlowViewStillReportsItsLoadError() async throws {
    let handler = RecordingEventHandler()
    let view = AdaptyPaywallNativeView(
      frame: .zero, viewIdentifier: 2, arguments: nil, binaryMessenger: nil, eventHandler: handler)

    try await Task.sleep(nanoseconds: 300_000_000)
    XCTAssertEqual(handler.eventIds, ["flow_view_did_receive_error"])
    withExtendedLifetime(view) {}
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
