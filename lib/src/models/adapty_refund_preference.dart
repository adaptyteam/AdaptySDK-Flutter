import 'package:meta/meta.dart' show immutable;

part 'private/adapty_refund_preference_json_builder.dart';

/// The refund preference of the current user for Refund Saver, which you set with [Adapty.updateRefundPreference]
/// and read with [Adapty.getServerRefundSaverSettings].
///
/// Four preferences are known: [noPreference], [grant], [decline] and [grantProrated]. The server can return one that
/// this SDK version doesn't know, so don't assume the list is complete; compare preferences with `==`. You can create
/// a preference yourself, for example one that Adapty added after this version: the SDK sends it as it is and doesn't
/// check it.
@immutable
class AdaptyRefundPreference {
  /// The identifier of the preference, such as `grant` or `no_preference`.
  final String value;

  /// A preference with the given [value]. Equal to the constant with the same value, if there is one.
  const AdaptyRefundPreference(this.value);

  /// No preference. The server returns it for a user whose preference was never set.
  static const noPreference = AdaptyRefundPreference('no_preference');

  /// Prefer that the refund is granted.
  static const grant = AdaptyRefundPreference('grant');

  /// Prefer that the refund is declined.
  static const decline = AdaptyRefundPreference('decline');

  /// Prefer that a prorated refund is granted.
  static const grantProrated = AdaptyRefundPreference('grant_prorated');

  @override
  bool operator ==(Object other) => other is AdaptyRefundPreference && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'AdaptyRefundPreference($value)';
}
