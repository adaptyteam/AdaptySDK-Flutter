/// The virtual currency balances of a profile reach the app by currency id on every path a profile takes — the answer
/// to a call, a purchase result, a profile update — because each of them reads the profile the same way. A balance
/// the SDK can't read, such as a negative or a fractional one, is left out of the profile with one warning in the log
/// of the runtime of the call or the event, and the other balances and the rest of the answer stay as they are. A
/// balance above the largest `int` reads as the largest `int`, with one warning. A profile without balances has
/// none.
import 'dart:convert';

import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:adapty_flutter/src/models/adapty_paywall_product.dart';
import 'package:adapty_flutter/src/models/adapty_virtual_currency_balance.dart'
    show AdaptyVirtualCurrencyBalancesJSONBuilder;
import 'package:adapty_flutter/src/runtime/adapty_platform_info.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/capturing_log_sink.dart';
import 'support/fake_transport.dart';
import 'support/test_platform_info.dart';
import 'support/test_runtime.dart';

const _ios = TestPlatformInfo(isIOS: true, isAndroid: false, viewKind: AdaptyPlatformViewKind.uiKit, logTag: 'i');

const _product = {
  'vendor_product_id': 'com.app.yearly',
  'adapty_product_id': 'adapty-yearly',
  'access_level_id': 'premium',
  'product_type': 'annual',
  'paywall_product_index': 0,
  'paywall_variation_id': 'variation-id',
  'paywall_ab_test_name': 'ab-test',
  'paywall_name': 'Paywall',
  'localized_description': 'Premium for a year',
  'localized_title': 'Premium',
  'price': {'amount': 119.88, 'currency_code': 'EUR', 'currency_symbol': '€', 'localized_string': '119,88 €'},
};

/// The smallest profile the native side writes, with [vc] under `virtual_currencies`, or without the key.
Map<String, dynamic> _profile(Object? vc, {bool withKey = true}) => {
  'profile_id': 'profile-1',
  'segment_hash': 'segment-hash',
  'timestamp': 1,
  'is_test_user': false,
  if (withKey) 'virtual_currencies': vc,
};

/// The same profile as JSON text, with [vc] written as it is under `virtual_currencies`, as the native side writes it.
String _profileJson(String vc) =>
    '{"profile_id": "profile-1", "segment_hash": "segment-hash", "timestamp": 1, "is_test_user": false, '
    '"virtual_currencies": $vc}';

String _entryWarning(String id, Object? value) =>
    'Adapty received a virtual currency balance it can\'t read, "$id": ${jsonEncode(value)}, and leaves that currency '
    'out of the profile.';

String _clampWarning(String id, Object? value) =>
    'Adapty received a virtual currency balance above 9223372036854775807, "$id": ${jsonEncode(value)}, and reads it '
    'as 9223372036854775807.';

String _wholeWarning(Object? value) =>
    'Adapty received virtual currency balances it can\'t read, ${jsonEncode(value)}, and reads them as none.';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AdaptyLogLevel savedLevel;
  late FakeTransport fake;
  late CapturingLogSink sink;

  /// The warning lines in the log of the runtime of the test.
  List<String> warnings() => [
    for (final (l, m) in sink.lines)
      if (l == AdaptyLogLevel.warn) m,
  ];

  setUp(() {
    savedLevel = AdaptyLogger.logLevel;
    AdaptyLogger.logLevel = AdaptyLogLevel.info;
    fake = FakeTransport();
    sink = CapturingLogSink();
    installTestRuntime(transport: fake, platform: _ios, logSink: sink);
  });
  tearDown(() => AdaptyLogger.logLevel = savedLevel);

  test('balances reach the app by case-sensitive currency id, with zeros, whole doubles and unknown keys', () async {
    fake.reply(
      'get_profile',
      _profile({
        'COINS': {'available': 120},
        'coins': {'available': 0},
        'GEMS': {'available': 3, 'pending': 7},
        'WHOLE': {'available': 120.0},
        'NEG_ZERO': {'available': -0.0},
      }),
    );

    final p = await Adapty().getProfile();

    expect(p.virtualCurrencies.map((id, b) => MapEntry(id, b.available)), {
      'COINS': 120,
      'coins': 0,
      'GEMS': 3,
      'WHOLE': 120,
      'NEG_ZERO': 0,
    });
    expect(warnings(), isEmpty);
  });

  test('a balance above the largest int reads as the largest int, with one warning', () async {
    fake.reply(
      'get_profile',
      _profile({
        'MAX': {'available': 9223372036854775807},
        'JUST_BELOW': {'available': 9223372036854774784.0},
        'EDGE': {'available': 9223372036854775808.0},
        'BIG': {'available': 1.8446744073709552e19},
      }),
    );

    final p = await Adapty().getProfile();

    expect(p.virtualCurrencies.map((id, b) => MapEntry(id, b.available)), {
      'MAX': 9223372036854775807,
      'JUST_BELOW': 9223372036854774784,
      'EDGE': 9223372036854775807,
      'BIG': 9223372036854775807,
    });
    expect(warnings(), [
      _clampWarning('EDGE', {'available': 9223372036854775808.0}),
      _clampWarning('BIG', {'available': 1.8446744073709552e19}),
    ]);
  });

  test('a profile without balances has none, with no warning, whether the key is left out, null or empty', () async {
    for (final profile in [_profile(null, withKey: false), _profile(null), _profile(<String, Object?>{})]) {
      fake.reply('get_profile', profile);
      expect((await Adapty().getProfile()).virtualCurrencies, isEmpty, reason: '$profile');
    }
    expect(warnings(), isEmpty);
  });

  test('a balance it can\'t read is left out with one warning each, and the other balances stay', () async {
    final bad = <String, Object?>{
      'NEG': {'available': -1},
      'NEG_WHOLE': {'available': -5.0},
      'FRAC': {'available': 2.5},
      'STR': {'available': '5'},
      'NULL': {'available': null},
      'NONE': <String, Object?>{},
      'LIST': [1],
    };
    fake.reply(
      'get_profile',
      _profile({
        'COINS': {'available': 120},
        ...bad,
      }),
    );

    final p = await Adapty().getProfile();

    expect(p.virtualCurrencies.keys, ['COINS']);
    expect(warnings(), [for (final MapEntry(:key, :value) in bad.entries) _entryWarning(key, value)]);
  });

  test(
    'the largest balance iOS writes, 2^64 - 1 as a JSON integer, reads as the largest int, with one warning',
    () async {
      fake.replyJson('get_profile', _profileJson('{"BIG": {"available": 18446744073709551615}}'));

      final p = await Adapty().getProfile();

      expect(p.virtualCurrencies.map((id, b) => MapEntry(id, b.available)), {'BIG': 9223372036854775807});
      // A JSON integer above the largest int decodes as a double, and the warning shows it as decoded.
      expect(warnings(), [
        'Adapty received a virtual currency balance above 9223372036854775807, "BIG": '
            '{"available":18446744073709552000.0}, and reads it as 9223372036854775807.',
      ]);
    },
  );

  test('a balance too large for a double, which decodes as infinity, is left out with one warning', () async {
    fake.replyJson('get_profile', _profileJson('{"COINS": {"available": 1}, "INF": {"available": 1e400}}'));

    expect((await Adapty().getProfile()).virtualCurrencies.keys, ['COINS']);
    expect(warnings(), [
      'Adapty received a virtual currency balance it can\'t read, "INF": {"available":"Infinity"}, and leaves that '
          'currency out of the profile.',
    ]);
  });

  // JSON can't carry a NaN, so no reply holds one; the balances are read here as the decoder of a reply reads them.
  test('a balance that is NaN is left out with one warning, and the other balances stay', () {
    final balances = <String, dynamic>{
      'virtual_currencies': {
        'COINS': {'available': 1},
        'NAN': {'available': double.nan},
      },
    }.virtualCurrencyBalances('virtual_currencies');

    expect(balances.map((id, b) => MapEntry(id, b.available)), {'COINS': 1});
    expect(warnings(), [
      'Adapty received a virtual currency balance it can\'t read, "NAN": {"available":"NaN"}, and leaves that '
          'currency out of the profile.',
    ]);
  });

  test('balances that are not an object read as none, with one warning', () async {
    final values = <Object?>[
      [1, 2],
      'x',
      5,
      true,
    ];
    for (final value in values) {
      fake.reply('get_profile', _profile(value));
      expect((await Adapty().getProfile()).virtualCurrencies, isEmpty, reason: '$value');
    }

    expect(warnings(), [for (final value in values) _wholeWarning(value)]);
  });

  test('balances with the same amount are equal and print it', () async {
    fake.reply(
      'get_profile',
      _profile({
        'A': {'available': 5},
        'B': {'available': 5.0},
        'C': {'available': 6},
      }),
    );

    final vc = (await Adapty().getProfile()).virtualCurrencies;

    expect(vc['A'], vc['B']);
    expect(vc['A'].hashCode, vc['B'].hashCode);
    expect(vc['A'] == vc['C'], isFalse);
    expect(vc['A'].toString(), 'AdaptyVirtualCurrencyBalance(available: 5)');
  });

  test('a successful purchase with a balance it can\'t read still succeeds', () async {
    fake.reply('make_purchase', {
      'type': 'success',
      'profile': _profile({
        'NEG': {'available': -1},
      }),
    });

    final r = await Adapty().makePurchase(product: AdaptyPaywallProductJSONBuilder.fromJsonValue(_product));

    expect(
      r,
      isA<AdaptyPurchaseResultSuccess>().having((s) => s.profile.virtualCurrencies, 'virtualCurrencies', isEmpty),
    );
    expect(warnings(), [
      _entryWarning('NEG', {'available': -1}),
    ]);
  });

  test(
    'a profile update with a balance it can\'t read reaches the stream, with the warning in the log of the runtime',
    () async {
      final next = Adapty().didUpdateProfileStream.first;

      await fake.deliver('did_load_latest_profile', {
        'profile': _profile({
          'COINS': {'available': 5},
          'NEG': {'available': -1},
        }),
      });

      expect((await next).virtualCurrencies.keys, ['COINS']);
      expect(warnings(), [
        _entryWarning('NEG', {'available': -1}),
      ]);
    },
  );
}
