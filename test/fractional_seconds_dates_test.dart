/// A date of a profile with 1 to 9 digits of fractional seconds, ending in `Z` or in `+0000`, decodes to the same
/// instant whatever the digits and the ending are.
import 'dart:convert';

import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = MethodChannel('flutter.adapty.com/adapty');

/// The whole second every date below starts with.
final _wholeSecond = DateTime.utc(2026, 8, 24, 9, 34, 24);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<DateTime> activatedAtOf(String date) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      _channel,
      (call) async => jsonEncode({'success': _profile(activatedAt: date)}),
    );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null),
    );

    final profile = await Adapty().getProfile();

    return profile.accessLevels['premium']!.activatedAt;
  }

  for (final ending in ['Z', '+0000']) {
    for (var digits = 1; digits <= 9; digits++) {
      test(
        'a date with $digits fractional digit(s) and $ending keeps the digits it has, up to the microseconds',
        () async {
          final fraction = '712345678'.substring(0, digits);
          final decoded = await activatedAtOf('2026-08-24T09:34:24.$fraction$ending');

          final expectedMicroseconds = int.parse(fraction.padRight(9, '0').substring(0, 6));
          expect(decoded.isUtc, isTrue);
          expect(decoded, _wholeSecond.add(Duration(microseconds: expectedMicroseconds)));
        },
      );
    }

    test('a date without fractional seconds and $ending is the whole second', () async {
      expect(await activatedAtOf('2026-08-24T09:34:24$ending'), _wholeSecond);
    });
  }

  test('the same fractional digits give the same instant with Z and with +0000', () async {
    for (var digits = 1; digits <= 9; digits++) {
      final fraction = '712345678'.substring(0, digits);
      final withZ = await activatedAtOf('2026-08-24T09:34:24.${fraction}Z');
      final withOffset = await activatedAtOf('2026-08-24T09:34:24.$fraction+0000');

      expect(withOffset.isAtSameMomentAs(withZ), isTrue, reason: '$digits digit(s)');
      expect(withOffset.isUtc, withZ.isUtc, reason: '$digits digit(s)');
    }
  });
}

Map<String, dynamic> _profile({required String activatedAt}) => {
  'profile_id': 'profile-id',
  'segment_hash': 'segment-hash',
  'timestamp': 1760436000000,
  'is_test_user': false,
  'paid_access_levels': {
    'premium': {
      'id': 'premium',
      'is_active': true,
      'vendor_product_id': 'weekly.premium.599',
      'store': 'app_store',
      'activated_at': activatedAt,
      'is_lifetime': false,
      'will_renew': true,
      'is_in_grace_period': false,
      'is_refund': false,
    },
  },
};
