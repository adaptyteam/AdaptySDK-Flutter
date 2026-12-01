/// Detaching the app's flows observer gives the flows back to the SDK defaults: an observer that handles an action
/// without calling the base keeps the flow open, `setFlowsEventsObserver(null)` makes the close action dismiss it
/// again, and an observer set afterwards takes the actions over once more.
import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_transport.dart';
import 'support/test_runtime.dart';

const _view = {'id': 'view-1', 'placement_id': 'placement-id', 'variation_id': 'variation-id'};

const _close = {'type': 'close'};

/// An observer that handles every action itself: the base `flowViewDidPerformAction`, which closes on a close
/// action, is never called.
class _HandlingObserver extends AdaptyUIFlowsEventsObserver {
  final actions = <AdaptyUIAction>[];

  @override
  void flowViewDidPerformAction(AdaptyUIFlowView view, AdaptyUIAction action) => actions.add(action);

  @override
  void flowViewDidFinishPurchase(
    AdaptyUIFlowView view,
    AdaptyPaywallProduct product,
    AdaptyPurchaseResult purchaseResult,
  ) {}

  @override
  void flowViewDidFinishRestore(AdaptyUIFlowView view, AdaptyProfile profile) {}

  @override
  void flowViewDidReceiveError(AdaptyUIFlowView view, AdaptyError error) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeTransport fake;

  setUp(() {
    fake = FakeTransport();
    installTestRuntime(transport: fake);
    addTearDown(() => AdaptyUI().setFlowsEventsObserver(null));
  });

  Future<void> tapClose() async {
    await fake.deliver('flow_view_did_perform_action', {'view': _view, 'action': _close});
    await pumpEventQueue();
  }

  List<String> nativeCalls() => fake.calls.map((call) => call.$1).toList();

  test('an observer that handles the close action itself keeps the flow open', () async {
    final observer = _HandlingObserver();
    AdaptyUI().setFlowsEventsObserver(observer);

    await tapClose();

    expect(observer.actions.single, isA<CloseAction>());
    expect(nativeCalls(), isEmpty);
  });

  test('after the observer is set to null the close action dismisses the flow', () async {
    final observer = _HandlingObserver();
    AdaptyUI().setFlowsEventsObserver(observer);
    await tapClose();
    expect(nativeCalls(), isEmpty);

    AdaptyUI().setFlowsEventsObserver(null);
    await tapClose();

    expect(nativeCalls(), ['adapty_ui_dismiss_flow_view']);
    expect(fake.calls.single.$2, {'id': 'view-1', 'destroy': true});
    expect(observer.actions, hasLength(1), reason: 'the detached observer gets no further action');
  });

  test('an observer set again takes the close action over from the default', () async {
    AdaptyUI().setFlowsEventsObserver(_HandlingObserver());
    AdaptyUI().setFlowsEventsObserver(null);
    final second = _HandlingObserver();
    AdaptyUI().setFlowsEventsObserver(second);

    await tapClose();

    expect(second.actions.single, isA<CloseAction>());
    expect(nativeCalls(), isEmpty);
  });
}
