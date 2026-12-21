import 'package:meta/meta.dart' show immutable;

import 'adapty_refund_preference.dart';
import 'private/json_builder.dart';

part 'private/adapty_refund_saver_settings_json_builder.dart';

/// The Refund Saver settings of the current user as they are stored on the Adapty server, from
/// [Adapty.getServerRefundSaverSettings].
@immutable
class AdaptyRefundSaverSettings {
  /// `true` if the user gave the consent you set with [Adapty.updateCollectingRefundDataConsent], `false` if they
  /// refused, `null` if it was never set. When it is `null`, Adapty uses [appDefaultCollectingRefundDataConsent].
  final bool? collectingRefundDataConsent;

  /// The consent set for the app in the Adapty Dashboard, which Adapty uses for a user whose
  /// [collectingRefundDataConsent] is `null`.
  final bool appDefaultCollectingRefundDataConsent;

  /// The refund preference of the user; [AdaptyRefundPreference.noPreference] if it was never set. A stored
  /// [AdaptyRefundPreference.grantProrated] is returned as [AdaptyRefundPreference.grant].
  final AdaptyRefundPreference refundPreference;

  const AdaptyRefundSaverSettings._(
    this.collectingRefundDataConsent,
    this.appDefaultCollectingRefundDataConsent,
    this.refundPreference,
  );

  @override
  bool operator ==(Object other) =>
      other is AdaptyRefundSaverSettings &&
      other.collectingRefundDataConsent == collectingRefundDataConsent &&
      other.appDefaultCollectingRefundDataConsent == appDefaultCollectingRefundDataConsent &&
      other.refundPreference == refundPreference;

  @override
  int get hashCode => Object.hash(collectingRefundDataConsent, appDefaultCollectingRefundDataConsent, refundPreference);

  @override
  String toString() =>
      'AdaptyRefundSaverSettings(collectingRefundDataConsent: $collectingRefundDataConsent, '
      'appDefaultCollectingRefundDataConsent: $appDefaultCollectingRefundDataConsent, '
      'refundPreference: $refundPreference)';
}
