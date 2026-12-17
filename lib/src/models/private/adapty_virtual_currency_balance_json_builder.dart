part of '../adapty_virtual_currency_balance.dart';

extension AdaptyVirtualCurrencyBalancesJSONBuilder on Map<String, dynamic> {
  /// The balances under [key], by currency id. A balance is read from an `available` that is an [int] of 0 or more,
  /// or a whole [double] of 0 or more, the form a JSON integer above the largest [int] takes; one of 2^63 or more reads
  /// as 9223372036854775807, with a warning. Any other balance is left out, with a warning that names its currency.
  ///
  /// Balances left out or `null` read as none; a value that is not an object reads as none, with a warning.
  Map<String, AdaptyVirtualCurrencyBalance> virtualCurrencyBalances(String key) {
    final balances = <String, AdaptyVirtualCurrencyBalance>{};
    final value = this[key];
    if (value == null) return balances;
    if (value is! Map<String, dynamic>) {
      AdaptyLogger.write(
        AdaptyLogLevel.warn,
        'Adapty received virtual currency balances it can\'t read, ${_describe(value)}, and reads them as none.',
      );
      return balances;
    }

    for (final MapEntry(key: id, value: balance) in value.entries) {
      final available = balance is Map<String, dynamic> ? balance[_Keys.available] : null;
      if (available is int && available >= 0) {
        balances[id] = AdaptyVirtualCurrencyBalance._(available);
      } else if (available is double &&
          available.isFinite &&
          available >= 0 &&
          available == available.truncateToDouble()) {
        if (available < _maxIntPlusOne) {
          balances[id] = AdaptyVirtualCurrencyBalance._(available.toInt());
        } else {
          AdaptyLogger.write(
            AdaptyLogLevel.warn,
            'Adapty received a virtual currency balance above $_maxInt, "$id": ${_describe(balance)}, and reads it as '
            '$_maxInt.',
          );
          balances[id] = const AdaptyVirtualCurrencyBalance._(_maxInt);
        }
      } else {
        AdaptyLogger.write(
          AdaptyLogLevel.warn,
          'Adapty received a virtual currency balance it can\'t read, "$id": ${_describe(balance)}, and leaves that '
          'currency out of the profile.',
        );
      }
    }
    return balances;
  }
}

/// The largest [int], 2^63 − 1, which a larger balance reads as.
///
/// Written as a shift, which is 2^63 − 1 on iOS and Android, because the web compilers reject an integer literal that
/// JavaScript can't hold exactly, and an app with a web target still compiles this package.
const _maxInt = -1 >>> 1;

/// 2^63, the smallest whole double that is too large for an [int].
const _maxIntPlusOne = 9223372036854775808.0;

/// [value] as JSON, as decoded from what the native side sent; a number JSON can't hold, such as infinity, as its text.
String _describe(Object? value) => jsonEncode(value, toEncodable: (object) => '$object');

class _Keys {
  static const available = 'available';
}
