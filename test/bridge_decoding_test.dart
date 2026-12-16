/// What the SDK does with a reply of the native side that is odd but not broken: a date in each form the contract
/// allows, a value of an enum this version does not know, numbers with a fraction or of a large size, a call the native
/// side has no method for, a call with no native plugin behind it, and an error code with or without a constant in
/// this version. Every test runs on its own runtime over a `FakeTransport`; none needs the method channel, because the
/// one thing only the channel does here, letting `MissingPluginException` through unchanged, is pinned by
/// `runtime/method_channel_transport_test.dart`. What needs a native SDK or a device (the native half of the error
/// replies, the flow analytics event the native side builds) belongs to the device layer.
///
/// Cases pinned elsewhere are not repeated here: one enum value at a time in `unknown_store_values_test.dart`, every
/// payment mode and period unit in `contract/responses_test.dart`, the custom attributes of a profile in
/// `custom_attribute_numbers_test.dart`, the iOS reply to an unknown method in `store_messages_test.dart`, and a
/// `PlatformException` in place of a reply in `runtime/channel_behaviour_test.dart` and `preload_flows_test.dart`.
import 'dart:async';

import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:adapty_flutter/src/models/adapty_flow.dart';
import 'package:adapty_flutter/src/runtime/adapty_platform_info.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_transport.dart';
import 'support/test_platform_info.dart';
import 'support/test_runtime.dart';

const _android = TestPlatformInfo(isIOS: false, isAndroid: true, viewKind: AdaptyPlatformViewKind.android, logTag: 'a');

const _view = {'id': 'view-id', 'placement_id': 'placement-id', 'variation_id': 'variation-id'};

/// The message of the Android SDK for a method it has no name for.
const _methodNotFound = 'Method show_store_messages not found';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeTransport fake;

  setUp(() {
    fake = FakeTransport();
    installTestRuntime(transport: fake);
  });

  group('dates of the contract: every date field of a profile reads the same whatever its form', () {
    // The contract (`Date` of cross_platform.yaml): a fraction of 1 to 9 digits, and the zone `Z` or `+0000`.
    // iOS writes `.SSSZ`, Android passes the string of the backend on, such as `.727000+0000`.
    test('every date field of a profile reads the same, each written in another form', () async {
      final accessLevel = _accessLevel()
        ..['renewed_at'] = '2026-08-24T09:34:24.727+0000'
        ..['expires_at'] = '2026-08-24T09:34:24.727000+0000'
        ..['starts_at'] = '2026-08-24T09:34:24.727000Z'
        ..['unsubscribed_at'] = '2026-08-24T09:34:24.727000000+0000'
        ..['billing_issue_detected_at'] = '2026-08-24T09:34:24.727000000Z';
      final subscription = _subscription(activatedAt: '2026-08-24T09:34:24.727000+0000')
        ..['expires_at'] = '2026-08-24T09:34:24.727+0000';
      fake.reply('get_profile', _profile(accessLevel: accessLevel, subscription: subscription));

      final profile = await Adapty().getProfile();

      final level = profile.accessLevels['premium']!;
      final dates = [
        level.activatedAt,
        level.renewedAt,
        level.expiresAt,
        level.startsAt,
        level.unsubscribedAt,
        level.billingIssueDetectedAt,
        profile.subscriptions['weekly.premium.599']!.activatedAt,
        profile.subscriptions['weekly.premium.599']!.expiresAt,
      ];
      expect(dates.map((date) => date!.millisecondsSinceEpoch).toSet(), {
        DateTime.utc(2026, 8, 24, 9, 34, 24, 727).millisecondsSinceEpoch,
      });
      expect(dates.every((date) => date!.isUtc), isTrue);
    });
  });

  group('an enum value this version does not know decodes as a fallback and keeps the rest of the model', () {
    test('a product with an unknown payment mode, offer type, period unit and renewal type decodes whole', () async {
      final products = await _paywallProducts(fake, [
        _product(
          offerType: 'future_offer_type',
          paymentMode: 'future_payment_mode',
          periodUnit: 'future_unit',
          renewalType: 'future_renewal_type',
        ),
      ]);

      final product = products.single;
      expect(product.vendorProductId, 'yearly.premium');
      expect(product.accessLevelId, 'premium');
      expect(product.paywallName, 'Paywall');
      expect(product.localizedTitle, 'Premium');
      expect(product.localizedDescription, 'Premium for a year');
      expect(product.price.amount, 119.88);
      expect(product.price.currencyCode, 'EUR');
      expect(product.price.localizedString, '€119.88');
      final subscription = product.subscription!;
      expect(subscription.renewalType, AdaptyRenewalType.autorenewable);
      expect(subscription.period.unit, AdaptyPeriodUnit.unknown);
      expect(subscription.period.numberOfUnits, 1);
      expect(subscription.localizedPeriod, '1 year');
      expect(subscription.basePlanId, 'yearly-base');
      final offer = subscription.offer!;
      expect(offer.identifier.id, 'intro-offer');
      expect(offer.identifier.type, AdaptySubscriptionOfferType.introductory);
      final phase = offer.phases.single;
      expect(phase.paymentMode, AdaptyPaymentMode.unknown);
      expect(phase.numberOfPeriods, 1);
      expect(phase.price.amount, 0);
      expect(phase.subscriptionPeriod.unit, AdaptyPeriodUnit.week);
      expect(phase.subscriptionPeriod.numberOfUnits, 1);
    });

    test('a product with unknown values does not take the products next to it out of the list', () async {
      final products = await _paywallProducts(fake, [
        _product(id: 'first', paymentMode: 'pay_as_you_go'),
        _product(id: 'second', offerType: 'future_offer_type', paymentMode: 'future_payment_mode'),
        _product(id: 'third', renewalType: 'prepaid', periodUnit: 'month'),
      ]);

      expect(products.map((product) => product.vendorProductId), ['first', 'second', 'third']);
      expect(products[0].subscription!.offer!.phases.single.paymentMode, AdaptyPaymentMode.payAsYouGo);
      expect(products[1].subscription!.offer!.phases.single.paymentMode, AdaptyPaymentMode.unknown);
      expect(products[2].subscription!.renewalType, AdaptyRenewalType.prepaid);
      expect(products[2].subscription!.period.unit, AdaptyPeriodUnit.month);
    });

    test('the string fields of a profile carry a value this version does not know as it arrived', () async {
      final accessLevel = _accessLevel()
        ..['store'] = 'future_store'
        ..['active_introductory_offer_type'] = 'future_offer_type'
        ..['active_promotional_offer_type'] = 'future_promo_type'
        ..['cancellation_reason'] = 'future_reason';
      final subscription = _subscription(activatedAt: '2026-08-24T09:34:24.727Z')
        ..['store'] = 'future_store'
        ..['active_introductory_offer_type'] = 'future_offer_type'
        ..['cancellation_reason'] = 'future_reason';
      fake.reply('get_profile', _profile(accessLevel: accessLevel, subscription: subscription));

      final profile = await Adapty().getProfile();

      final level = profile.accessLevels['premium']!;
      expect(level.store, 'future_store');
      expect(level.activeIntroductoryOfferType, 'future_offer_type');
      expect(level.activePromotionalOfferType, 'future_promo_type');
      expect(level.cancellationReason, 'future_reason');
      expect(level.isActive, isTrue);
      expect(level.willRenew, isTrue);
      final kept = profile.subscriptions['weekly.premium.599']!;
      expect(kept.store, 'future_store');
      expect(kept.activeIntroductoryOfferType, 'future_offer_type');
      expect(kept.cancellationReason, 'future_reason');
    });
  });

  group('prices and numeric values keep their value and their type through the bridge', () {
    test('a price of any size, with or without a fraction, decodes as the same double', () async {
      // A price without a fraction (as in yen) arrives as a whole JSON number, and one with a fraction as a decimal one.
      const prices = <num>[1200, 9.99, 1234.56, 99999999.99, 9007199254740991, 0, 0.01];
      final products = await _paywallProducts(fake, [
        for (final (index, amount) in prices.indexed) _product(id: 'product-$index', amount: amount),
      ]);

      final amounts = products.map((product) => product.price.amount).toList();
      expect(amounts, prices.map((amount) => amount.toDouble()).toList());
      expect(amounts, everyElement(isA<double>()));
    });

    test('numeric custom attributes of updateProfile go out as JSON numbers with their value', () async {
      final params = AdaptyProfileParametersBuilder()
        ..setCustomDoubleAttribute(72.5, 'weight')
        ..setCustomDoubleAttribute(9.99, 'cents')
        ..setCustomDoubleAttribute(1234.56, 'thousands')
        ..setCustomDoubleAttribute(1e15, 'large')
        ..setCustomDoubleAttribute(-0.5, 'negative')
        ..setCustomDoubleAttribute(0.1 + 0.2, 'binary')
        ..setCustomStringAttribute('30', 'text');

      await Adapty().updateProfile(params.build());

      expect(_request(fake, 'update_profile')['params']['custom_attributes'], {
        'weight': 72.5,
        'cents': 9.99,
        'thousands': 1234.56,
        'large': 1e15,
        'negative': -0.5,
        'binary': 0.1 + 0.2,
        'text': '30',
      });
    });

    test('a whole number attribute goes out as `30.0`, not as `30` or `"30"`', () async {
      await Adapty().updateProfile((AdaptyProfileParametersBuilder()..setCustomDoubleAttribute(30, 'whole')).build());

      // The transport decodes the JSON it was sent: `30.0` decodes as a double, `30` as an int, `"30"` as a string.
      final whole = _request(fake, 'update_profile')['params']['custom_attributes']['whole'];
      expect(whole, isA<double>());
      expect(whole, 30.0);
    });

    test('a numeric parameter of a flow analytics event reaches the observer as the same number', () async {
      final observer = _EventObserver();
      AdaptyUI().setFlowsEventsObserver(observer);

      await fake.deliver('flow_view_did_receive_analytic_event', {
        'view': _view,
        'name': 'flow_screen_showed',
        'params': {'screen_order': 2, 'price': 9.99, 'screen_id': 'screen-2'},
      });
      await pumpEventQueue();

      final (name, params) = observer.analyticEvents.single;
      expect(name, 'flow_screen_showed');
      expect(params, {'screen_order': 2, 'price': 9.99, 'screen_id': 'screen-2'});
      expect(params['screen_order'], isA<int>());
      expect(params['price'], isA<double>());
    });
  });

  group('a call the native side cannot serve fails with an AdaptyError, and nothing escapes', () {
    // Both natives route every method name to their cross-platform executor and always reply with a JSON string, never
    // with `notImplemented` (AdaptyFlutterPlugin.kt `onMethodCall`, SwiftAdaptyFlutterPlugin.swift `handle`). For a
    // method newer than the native pin the reply is the error 2006. The Android reply, built here after
    // android@4.8.0 AdaptyCallHandler.kt:109 (the `else` branch answers `methodNotFoundError(method)`) and :727, has
    // the message `Method <name> not found` and no detail. The iOS reply (ios@4.6.1 Request.swift:90 and
    // AdaptyPlugin+AdaptyJsonData.swift:28-33, unchanged at 4.8.0) is pinned by `store_messages_test.dart`.
    // Both natives know `show_store_messages`: it only stands in for a method newer than the native.
    test('a method the Android native has no name for fails with the error 2006 as the native sent it', () async {
      final android = FakeTransport()..replyError('show_store_messages', code: 2006, message: _methodNotFound);
      installTestRuntime(transport: android, platform: _android);

      final error = await _failureOf(() => Adapty().showStoreMessages());

      expect(error, _isError(AdaptyErrorCode.decodingFailed, _methodNotFound, null));
    });

    // Not a native reply: with no native plugin behind the channel (an engine without the plugin) the channel throws
    // `MissingPluginException`, which the transport lets through unchanged.
    test('a call with no native plugin behind it fails with an internal plugin error that names the method', () async {
      fake.throwOn('get_profile', MissingPluginException('No implementation found for method get_profile'));

      final error = await _failureOf(() => Adapty().getProfile());

      expect(
        error,
        isA<AdaptyError>()
            .having((e) => e.code, 'code', AdaptyErrorCode.internalPluginError)
            .having((e) => e.message, 'message', 'Internal plugin error in Adapty.get_profile()')
            .having((e) => e.detail, 'detail', allOf(contains('MissingPluginException'), contains('get_profile'))),
      );
    });
  });

  group('the code, the message and the detail of a native error reach the app, whether the code has a name or not', () {
    // Codes with a constant in this version (contract/error_codes.yaml): 0 `unknown`, 2003 `badRequest`, 3201
    // `operationInProgress`, 3202 `resolverFailure`; and 3020 (logout of an anonymous profile), a code of the natives
    // without one. Each is answered on a call that can raise it.
    final named = <({String method, int code, Future<Object?> Function() call})>[
      (method: 'get_profile', code: AdaptyErrorCode.unknown, call: () => Adapty().getProfile()),
      (method: 'get_flow', code: AdaptyErrorCode.badRequest, call: () => Adapty().getFlow(placementId: 'no_such')),
      (method: 'logout', code: 3020, call: () => Adapty().logout()),
      (
        method: 'show_store_messages',
        code: AdaptyErrorCode.operationInProgress,
        call: () => Adapty().showStoreMessages(),
      ),
      (method: 'show_store_messages', code: AdaptyErrorCode.resolverFailure, call: () => Adapty().showStoreMessages()),
    ];

    for (final (:method, :code, :call) in named) {
      test('$method answered with the code $code keeps the code, the message and the detail', () async {
        fake.replyError(method, code: code, message: 'Native message of $code', detail: 'detail of $code');

        await expectLater(call(), _throwsError(code, 'Native message of $code', 'detail of $code'));
      });
    }

    // Codes without a constant in any version: what a newer native could send.
    for (final code in [3203, 4999, 99999]) {
      test('get_profile answered with the unnamed code $code keeps the code, the message and the detail', () async {
        fake.replyError('get_profile', code: code, message: 'Native message of $code', detail: 'detail of $code');

        await expectLater(Adapty().getProfile(), _throwsError(code, 'Native message of $code', 'detail of $code'));
      });
    }

    test('an error without a detail has a null detail, and one with a message of non-ASCII text keeps it', () async {
      fake.replyError('get_profile', code: 99999, message: 'Ошибка: недоступно ¥ ✓');

      await expectLater(Adapty().getProfile(), _throwsError(99999, 'Ошибка: недоступно ¥ ✓', null));
    });

    test('a view call with an unnamed code keeps the code, the message and the detail', () async {
      fake.reply('adapty_ui_create_flow_view', _view);
      final view = await AdaptyUI().createFlowView(flow: _flow(), preferredLocales: const []);
      fake.replyError('adapty_ui_present_flow_view', code: 99999, message: 'Future error', detail: 'Future detail');

      await expectLater(AdaptyUI().presentFlowView(view), _throwsError(99999, 'Future error', 'Future detail'));
      await expectLater(view.present(), _throwsError(99999, 'Future error', 'Future detail'));
    });

    test('an unnamed code in an error event of a flow reaches the observer with the message and the detail', () async {
      final observer = _EventObserver();
      AdaptyUI().setFlowsEventsObserver(observer);

      await fake.deliver('flow_view_did_receive_error', {
        'view': _view,
        'error': {'adapty_code': 99999, 'message': 'Future error', 'detail': 'Future detail'},
      });
      await pumpEventQueue();

      expect(observer.errors.single, _isError(99999, 'Future error', 'Future detail'));
    });
  });
}

Matcher _isError(int code, String message, String? detail) => isA<AdaptyError>()
    .having((e) => e.code, 'code', code)
    .having((e) => e.message, 'message', message)
    .having((e) => e.detail, 'detail', detail);

Matcher _throwsError(int code, String message, String? detail) => throwsA(_isError(code, message, detail));

/// Runs [call], which has to fail, and returns its error. An error that escapes the call, such as one of a future
/// nobody awaits, fails the test.
Future<Object> _failureOf(Future<Object?> Function() call) async {
  final uncaught = <Object>[];
  Object? error;
  await runZonedGuarded(() async {
    try {
      await call();
    } catch (e) {
      error = e;
    }
    await pumpEventQueue();
  }, (e, _) => uncaught.add(e));
  expect(uncaught, isEmpty, reason: 'an error escaped the call');
  return error ?? fail('the call completed');
}

class _EventObserver extends AdaptyUIFlowsEventsObserver {
  final errors = <AdaptyError>[];
  final analyticEvents = <(String, Map<String, dynamic>)>[];

  @override
  void flowViewDidReceiveError(AdaptyUIFlowView view, AdaptyError error) => errors.add(error);

  @override
  void flowViewDidReceiveAnalyticEvent(AdaptyUIFlowView view, String name, Map<String, dynamic> params) =>
      analyticEvents.add((name, params));

  @override
  void flowViewDidFinishPurchase(
    AdaptyUIFlowView view,
    AdaptyPaywallProduct product,
    AdaptyPurchaseResult purchaseResult,
  ) {}

  @override
  void flowViewDidFinishRestore(AdaptyUIFlowView view, AdaptyProfile profile) {}
}

/// The decoded arguments of the only call made to [method].
Map<String, dynamic> _request(FakeTransport fake, String method) =>
    fake.calls.where((call) => call.$1 == method).single.$2;

Map<String, dynamic> _profile({required Map<String, dynamic> accessLevel, Map<String, dynamic>? subscription}) => {
  'profile_id': 'profile-id',
  'segment_hash': 'segment-hash',
  'timestamp': 1760436000000,
  'is_test_user': false,
  'paid_access_levels': {'premium': accessLevel},
  if (subscription != null) 'subscriptions': {'weekly.premium.599': subscription},
};

Map<String, dynamic> _accessLevel() => {
  'id': 'premium',
  'is_active': true,
  'vendor_product_id': 'weekly.premium.599',
  'store': 'app_store',
  'activated_at': '2026-08-24T09:34:24.727Z',
  'is_lifetime': false,
  'will_renew': true,
  'is_in_grace_period': false,
  'is_refund': false,
};

Map<String, dynamic> _subscription({required String activatedAt}) => {
  'store': 'app_store',
  'vendor_product_id': 'weekly.premium.599',
  'is_active': true,
  'is_lifetime': false,
  'activated_at': activatedAt,
  'is_in_grace_period': false,
  'is_sandbox': false,
  'is_refund': false,
  'will_renew': true,
};

/// Decodes [products] as the reply of `get_paywall_products` to a flow fetched through `get_flow`.
Future<List<AdaptyPaywallProduct>> _paywallProducts(FakeTransport fake, List<Map<String, dynamic>> products) async {
  fake.reply(
    'get_flow',
    _flowJson(
      variations: [
        {
          'paywall_id': 'paywall-id',
          'paywall_name': 'Paywall',
          'variation_id': 'variation-id',
          'products': <dynamic>[],
        },
      ],
    ),
  );
  final flow = await Adapty().getFlow(placementId: 'placement-id');
  fake.reply('get_paywall_products', products);
  return Adapty().getPaywallProducts(flow: flow);
}

AdaptyFlow _flow() => AdaptyFlowJSONBuilder.fromJsonValue(_flowJson(variations: const []));

Map<String, dynamic> _flowJson({required List<Map<String, dynamic>> variations}) => {
  'placement': {
    'developer_id': 'placement-id',
    'audience_name': 'Audience',
    'revision': 1,
    'ab_test_name': 'ab-test',
    'placement_audience_version_id': 'placement-audience-version-id',
  },
  'flow_id': 'flow-id',
  'flow_name': 'Flow',
  'variation_id': 'variation-id',
  'remote_configs': <dynamic>[],
  'variations': variations,
  'response_created_at': 0,
};

/// A yearly subscription with an introductory offer of one free week, a hybrid product carrying the fields of both
/// platforms: each of [offerType], [paymentMode], [periodUnit] and [renewalType] carries the value under test, and
/// [amount] is the price.
Map<String, dynamic> _product({
  String id = 'yearly.premium',
  String offerType = 'introductory',
  String paymentMode = 'free_trial',
  String periodUnit = 'year',
  String renewalType = 'autorenewable',
  num amount = 119.88,
}) => {
  'vendor_product_id': id,
  'adapty_product_id': 'adapty-yearly',
  'access_level_id': 'premium',
  'product_type': 'annual',
  'paywall_product_index': 0,
  'paywall_variation_id': 'variation-id',
  'paywall_ab_test_name': 'ab-test',
  'paywall_name': 'Paywall',
  'localized_description': 'Premium for a year',
  'localized_title': 'Premium',
  'price': {'amount': amount, 'currency_code': 'EUR', 'currency_symbol': '€', 'localized_string': '€119.88'},
  'subscription': {
    'base_plan_id': 'yearly-base',
    'renewal_type': renewalType,
    'period': {'unit': periodUnit, 'number_of_units': 1},
    'localized_period': '1 year',
    'offer': {
      'offer_identifier': {'id': 'intro-offer', 'type': offerType},
      'phases': [
        {
          'price': {'amount': 0, 'currency_code': 'EUR', 'currency_symbol': '€', 'localized_string': '€0.00'},
          'number_of_periods': 1,
          'payment_mode': paymentMode,
          'subscription_period': {'unit': 'week', 'number_of_units': 1},
        },
      ],
    },
  },
  'payload_data': 'opaque-payload',
};
