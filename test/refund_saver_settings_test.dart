/// What `Adapty().getServerRefundSaverSettings()` sends and returns on iOS: one request without arguments, and the
/// user's consent, the app's default consent and the refund preference as the native wrote them. A consent that was
/// never set arrives as `null`, whether the native leaves the key out or writes `null`, and a preference this version
/// doesn't know is kept as it is, so it can be sent back unchanged. A reply without a required key, or with a key of
/// the wrong type, fails the call as an internal plugin error. On Android the call answers `null` without asking the native side; on iOS an app can turn a
/// timeout or a failure into that same `null`.
import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:adapty_flutter/src/models/adapty_refund_saver_settings.dart' show AdaptyRefundSaverSettingsJSONBuilder;
import 'package:adapty_flutter/src/runtime/adapty_platform_info.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_transport.dart';
import 'support/test_platform_info.dart';
import 'support/test_runtime.dart';

const _ios = TestPlatformInfo(isIOS: true, isAndroid: false, viewKind: AdaptyPlatformViewKind.uiKit, logTag: 'i');
const _android = TestPlatformInfo(isIOS: false, isAndroid: true, viewKind: AdaptyPlatformViewKind.android, logTag: 'a');

const _settings = {
  'collecting_refund_data_consent': true,
  'collecting_refund_data_default': false,
  'refund_preference': 'grant_prorated',
};

void main() {
  late FakeTransport fake;

  setUp(() {
    fake = FakeTransport();
  });

  test('on iOS it sends get_server_refund_saver_settings without arguments and returns the settings', () async {
    installTestRuntime(transport: fake, platform: _ios);
    fake.reply('get_server_refund_saver_settings', _settings);

    final s = (await Adapty().getServerRefundSaverSettings())!;

    expect(fake.calls.single.$1, 'get_server_refund_saver_settings');
    expect(fake.calls.single.$2, isEmpty);
    expect(
      [s.collectingRefundDataConsent, s.appDefaultCollectingRefundDataConsent, s.refundPreference],
      [true, false, AdaptyRefundPreference.grantProrated],
    );
  });

  test('a consent that was never set reads as null, whether the key is left out or null', () async {
    for (final payload in [
      {'collecting_refund_data_default': true, 'refund_preference': 'no_preference'},
      {
        'collecting_refund_data_consent': null,
        'collecting_refund_data_default': true,
        'refund_preference': 'no_preference',
      },
    ]) {
      final transport = FakeTransport();
      installTestRuntime(transport: transport, platform: _ios);
      transport.reply('get_server_refund_saver_settings', payload);

      final s = (await Adapty().getServerRefundSaverSettings())!;

      expect(s.collectingRefundDataConsent, isNull, reason: '$payload');
      expect(s.appDefaultCollectingRefundDataConsent, isTrue, reason: '$payload');
      expect(s.refundPreference, AdaptyRefundPreference.noPreference, reason: '$payload');
    }
  });

  test('a preference the server returns that this version does not know is kept and goes back as it is', () async {
    installTestRuntime(transport: fake, platform: _ios);
    fake.reply('get_server_refund_saver_settings', {
      'collecting_refund_data_default': true,
      'refund_preference': 'future_preference',
    });

    final s = (await Adapty().getServerRefundSaverSettings())!;
    expect(s.refundPreference, const AdaptyRefundPreference('future_preference'));

    await Adapty().updateRefundPreference(s.refundPreference);
    expect(fake.calls.last.$1, 'update_refund_preference');
    expect(fake.calls.last.$2, {'refund_preference': 'future_preference'});
  });

  test('on Android it returns null and sends nothing', () async {
    installTestRuntime(transport: fake, platform: _android);

    expect(await Adapty().getServerRefundSaverSettings(), isNull);
    expect(fake.calls, isEmpty);
  });

  test('a native error reaches the app as the same AdaptyError', () async {
    installTestRuntime(transport: fake, platform: _ios);
    fake.replyError('get_server_refund_saver_settings', code: 2005);

    await expectLater(
      Adapty().getServerRefundSaverSettings(),
      throwsA(isA<AdaptyError>().having((e) => e.code, 'code', 2005)),
    );
  });

  test('on iOS a call the native does not answer can time out to null, the answer Android gives', () async {
    installTestRuntime(transport: fake, platform: _ios);
    fake.reply('get_server_refund_saver_settings', _settings);
    final held = fake.hold('get_server_refund_saver_settings');

    final settings = await Adapty().getServerRefundSaverSettings().timeout(
      const Duration(milliseconds: 1),
      onTimeout: () => null,
    );

    expect(settings, isNull);
    held.complete();
    await pumpEventQueue();
  });

  test('on iOS a failed call can be caught to null, the answer Android gives', () async {
    installTestRuntime(transport: fake, platform: _ios);
    fake.replyError('get_server_refund_saver_settings', code: 2005);

    expect(await Adapty().getServerRefundSaverSettings().catchError((_) => null), isNull);
  });

  test('a reply without the refund preference fails the call as an internal plugin error', () async {
    installTestRuntime(transport: fake, platform: _ios);
    fake.reply('get_server_refund_saver_settings', {'collecting_refund_data_default': true});

    await expectLater(
      Adapty().getServerRefundSaverSettings(),
      throwsA(isA<AdaptyError>().having((e) => e.code, 'code', AdaptyErrorCode.internalPluginError)),
    );
  });

  test('a reply without the app default consent fails the call as an internal plugin error', () async {
    installTestRuntime(transport: fake, platform: _ios);
    fake.reply('get_server_refund_saver_settings', {
      'collecting_refund_data_consent': true,
      'refund_preference': 'grant',
    });

    await expectLater(
      Adapty().getServerRefundSaverSettings(),
      throwsA(isA<AdaptyError>().having((e) => e.code, 'code', AdaptyErrorCode.internalPluginError)),
    );
  });

  test('settings that differ in any one value are not equal', () {
    final settings = AdaptyRefundSaverSettingsJSONBuilder.fromJsonValue(Map.of(_settings));

    for (final (key, other) in [
      ('collecting_refund_data_consent', null),
      ('collecting_refund_data_consent', false),
      ('collecting_refund_data_default', true),
      ('refund_preference', 'grant'),
    ]) {
      final differing = AdaptyRefundSaverSettingsJSONBuilder.fromJsonValue({..._settings, key: other});
      expect(differing, isNot(settings), reason: '$key: $other');
    }
  });

  test('settings with the same values are equal and print their fields', () {
    final a = AdaptyRefundSaverSettingsJSONBuilder.fromJsonValue(Map.of(_settings));
    final b = AdaptyRefundSaverSettingsJSONBuilder.fromJsonValue(Map.of(_settings));

    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(
      a.toString(),
      'AdaptyRefundSaverSettings(collectingRefundDataConsent: true, '
      'appDefaultCollectingRefundDataConsent: false, refundPreference: AdaptyRefundPreference(grant_prorated))',
    );
  });

  test('a reply with a key of the wrong type fails the call as an internal plugin error', () async {
    for (final payload in <Map<String, Object?>>[
      {..._settings, 'collecting_refund_data_consent': 'yes'},
      {..._settings, 'collecting_refund_data_default': 'false'},
      {..._settings, 'collecting_refund_data_default': null},
      {..._settings, 'refund_preference': null},
      {..._settings, 'refund_preference': 1},
    ]) {
      final transport = FakeTransport();
      installTestRuntime(transport: transport, platform: _ios);
      transport.reply('get_server_refund_saver_settings', payload);

      await expectLater(
        Adapty().getServerRefundSaverSettings(),
        throwsA(isA<AdaptyError>().having((e) => e.code, 'code', AdaptyErrorCode.internalPluginError)),
        reason: '$payload',
      );
    }
  });
}
