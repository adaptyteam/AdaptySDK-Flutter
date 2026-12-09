/// A refund preference is the identifier of the current user's preference for Refund Saver. The known preferences
/// carry the identifiers of the contract, and a preference built at runtime equals the constant with the same
/// identifier. On iOS `Adapty().updateRefundPreference()` sends a preference as it is, a known one or any other,
/// without checking it; on Android it sends nothing.
import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:adapty_flutter/src/models/adapty_refund_preference.dart' show AdaptyRefundPreferenceJSONBuilder;
import 'package:adapty_flutter/src/runtime/adapty_platform_info.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_transport.dart';
import 'support/test_platform_info.dart';
import 'support/test_runtime.dart';

const _ios = TestPlatformInfo(isIOS: true, isAndroid: false, viewKind: AdaptyPlatformViewKind.uiKit, logTag: 'i');
const _android = TestPlatformInfo(isIOS: false, isAndroid: true, viewKind: AdaptyPlatformViewKind.android, logTag: 'a');

void main() {
  late FakeTransport fake;

  setUp(() {
    fake = FakeTransport();
  });

  test('the known preferences carry the identifiers of the contract', () {
    expect(
      [
        AdaptyRefundPreference.noPreference,
        AdaptyRefundPreference.grant,
        AdaptyRefundPreference.decline,
        AdaptyRefundPreference.grantProrated,
      ].map((p) => p.value),
      ['no_preference', 'grant', 'decline', 'grant_prorated'],
    );
  });

  test('a preference built at runtime equals the one with the same identifier, a known one too', () {
    final grant = AdaptyRefundPreferenceJSONBuilder.fromJsonValue(['gr', 'ant'].join());
    expect(grant, isNot(same(AdaptyRefundPreference.grant)));
    expect(grant, AdaptyRefundPreference.grant);
    expect(grant.hashCode, AdaptyRefundPreference.grant.hashCode);

    final a = AdaptyRefundPreference(['future', '_preference'].join());
    final b = AdaptyRefundPreference(['future_', 'preference'].join());
    expect(a, b);
    expect(a.hashCode, b.hashCode);

    expect(AdaptyRefundPreference.grant == AdaptyRefundPreference.grantProrated, isFalse);
    expect(AdaptyRefundPreference.grantProrated.toString(), 'AdaptyRefundPreference(grant_prorated)');
  });

  test('on iOS it sends grant_prorated', () async {
    installTestRuntime(transport: fake, platform: _ios);

    await Adapty().updateRefundPreference(AdaptyRefundPreference.grantProrated);

    expect(fake.calls.single.$1, 'update_refund_preference');
    expect(fake.calls.single.$2, {'refund_preference': 'grant_prorated'});
  });

  test('on iOS it sends a preference this version does not know as it is', () async {
    installTestRuntime(transport: fake, platform: _ios);

    await Adapty().updateRefundPreference(const AdaptyRefundPreference('future_preference'));

    expect(fake.calls.single.$1, 'update_refund_preference');
    expect(fake.calls.single.$2, {'refund_preference': 'future_preference'});
  });

  test('on iOS it sends an empty preference as it is, without checking it', () async {
    installTestRuntime(transport: fake, platform: _ios);

    await Adapty().updateRefundPreference(const AdaptyRefundPreference(''));

    expect(fake.calls.single.$1, 'update_refund_preference');
    expect(fake.calls.single.$2, {'refund_preference': ''});
  });

  test('on Android it sends nothing and completes', () async {
    installTestRuntime(transport: fake, platform: _android);

    await Adapty().updateRefundPreference(AdaptyRefundPreference.grantProrated);

    expect(fake.calls, isEmpty);
  });

  test('a native error reaches the app as the same AdaptyError', () async {
    installTestRuntime(transport: fake, platform: _ios);
    fake.replyError('update_refund_preference', code: 2002);

    await expectLater(
      Adapty().updateRefundPreference(AdaptyRefundPreference.grant),
      throwsA(isA<AdaptyError>().having((e) => e.code, 'code', 2002)),
    );
  });
}
