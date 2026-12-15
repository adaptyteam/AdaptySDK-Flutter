/// `Adapty().getPendingStoreMessageTypes()` answers `null` on Android, and on iOS an app can turn a timeout or a
/// failure of the call into that same `null` with `timeout(onTimeout:)` or `catchError`, without a type error.
import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:adapty_flutter/src/runtime/adapty_platform_info.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_transport.dart';
import 'support/test_platform_info.dart';
import 'support/test_runtime.dart';

const _ios = TestPlatformInfo(isIOS: true, isAndroid: false, viewKind: AdaptyPlatformViewKind.uiKit, logTag: 'i');

void main() {
  late FakeTransport fake;

  setUp(() {
    fake = FakeTransport();
  });

  test('on iOS a call the native does not answer can time out to null, the answer Android gives', () async {
    installTestRuntime(transport: fake, platform: _ios);
    fake.reply('get_pending_store_message_types', ['billing_issue']);
    final held = fake.hold('get_pending_store_message_types');

    final types = await Adapty().getPendingStoreMessageTypes().timeout(
      const Duration(milliseconds: 1),
      onTimeout: () => null,
    );

    expect(types, isNull);
    held.complete();
    await pumpEventQueue();
  });

  test('on iOS a failed call can be caught to null, the answer Android gives', () async {
    installTestRuntime(transport: fake, platform: _ios);
    fake.replyError('get_pending_store_message_types', code: 2006);

    expect(await Adapty().getPendingStoreMessageTypes().catchError((_) => null), isNull);
  });
}
