//
//  adapty_profile.dart
//  Adapty
//
//  Created by Aleksei Valiano on 25.11.2022.
//

import 'package:meta/meta.dart' show immutable;
import 'private/json_builder.dart';
import 'adapty_access_level.dart';
import 'adapty_external_attribution_provider.dart';
import 'adapty_non_subscription.dart';
import 'adapty_subscription.dart';
import 'adapty_virtual_currency_balance.dart';

part 'private/adapty_profile_json_builder.dart';

@immutable
class AdaptyProfile {
  /// An identifier of a user in Adapty.
  final String profileId;

  final String _segmentId;

  /// An identifier of a user in your system.
  ///
  /// [Nullable]
  final String? customerUserId;

  /// Previously set user custom attributes with `.updateProfile()` method.
  ///
  /// A number comes as a [double] on every platform, a whole one too. An attribute without a value can come as `null`.
  /// To be safe, read a number as a `num` or a `double`, not as an `int`.
  final Map<String, dynamic> customAttributes;

  /// The keys are access level identifiers configured by you in Adapty Dashboard.
  /// The values are Can be null if the customer has no access levels.
  final Map<String, AdaptyAccessLevel> accessLevels;

  /// The keys are product ids from a store. The values are information about subscriptions.
  /// Can be null if the customer has no subscriptions.
  final Map<String, AdaptySubscription> subscriptions;

  /// The keys are product ids from the store. The values are arrays of information about consumables.
  /// Can be null if the customer has no purchases.
  final Map<String, List<AdaptyNonSubscription>> nonSubscriptions;

  /// The balances of the user's virtual currencies, by currency id. Ids are case-sensitive.
  ///
  /// A profile from Adapty lists every currency of your app, with an [AdaptyVirtualCurrencyBalance.available] of 0
  /// for a currency the user has none of. Until the SDK has such a profile (on iOS, for example, when the app starts
  /// offline), the map can be empty or miss a currency, so treat a missing currency as an unknown balance, not as 0.
  /// A balance is the one of the last profile the SDK received and can be behind the balance in Adapty.
  final Map<String, AdaptyVirtualCurrencyBalance> virtualCurrencies;

  /// External attribution providers applied to the profile and available for segmentation.
  /// Known values are available as predefined constants, such as
  /// [AdaptyExternalAttributionProvider.appleAds]. Other identifiers may be emitted
  /// in future versions, so clients must tolerate unknown values via
  /// [AdaptyExternalAttributionProvider.rawValue].
  final List<AdaptyExternalAttributionProvider> appliedExternalAttributionProviders;

  final int _version;

  /// Indicates if the profile belongs to a test devices.
  /// Read more about test devices in [Adapty documentation](https://adapty.io/docs/test-devices).
  final bool isTestUser;

  const AdaptyProfile._(
    this.profileId,
    this._segmentId,
    this.customerUserId,
    this.customAttributes,
    this.accessLevels,
    this.subscriptions,
    this.nonSubscriptions,
    this.virtualCurrencies,
    this.appliedExternalAttributionProviders,
    this._version,
    this.isTestUser,
  );

  @override
  String toString() =>
      '(profileId: $profileId, '
      '_segmentId: $_segmentId, '
      'customerUserId: $customerUserId, '
      'customAttributes: $customAttributes, '
      'accessLevels: $accessLevels, '
      'subscriptions: $subscriptions, '
      'nonSubscriptions: $nonSubscriptions, '
      'virtualCurrencies: $virtualCurrencies, '
      'appliedExternalAttributionProviders: $appliedExternalAttributionProviders, '
      '_version: $_version, '
      'isTestUser: $isTestUser)';
}
