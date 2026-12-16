import 'dart:convert' show jsonEncode;

import 'package:meta/meta.dart' show immutable;

import '../adapty_logger.dart';
import 'adapty_log_level.dart';

part 'private/adapty_virtual_currency_balance_json_builder.dart';

/// The balance of one virtual currency of the user, in [AdaptyProfile.virtualCurrencies].
@immutable
class AdaptyVirtualCurrencyBalance {
  /// The amount of the currency the user has: 0 or more. On iOS, an amount above 9223372036854775807, the largest
  /// [int], reads as 9223372036854775807.
  final int available;

  const AdaptyVirtualCurrencyBalance._(this.available);

  @override
  bool operator ==(Object other) => other is AdaptyVirtualCurrencyBalance && other.available == available;

  @override
  int get hashCode => available.hashCode;

  @override
  String toString() => 'AdaptyVirtualCurrencyBalance(available: $available)';
}
