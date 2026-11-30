/// What the SDK does with a reply of the native side that is odd but not broken: a date in each form the contract
/// allows, a value of an enum this version does not know, numbers with a fraction or of a large size, a call the native
/// side has no method for, and an error code this version has no name for. One group per case of the bridge decoding
/// checks, named by its case id, so `flutter test --plain-name 37917 test/badenum_contract_test.dart` runs one case.
///
/// - 37916: the three date forms of the contract read as one instant
/// - 37917: an unknown enum value decodes as a fallback and the rest of the model is kept
/// - 37918: prices and numeric custom attributes keep their value and their type through the bridge
/// - 37926: a method the native side does not have fails the call with an error of the plugin
/// - 37919: the code, the message and the detail of a native error reach the app, also for an unknown code
///
/// The tests which already pin one value each stay where they are (`unknown_store_values_test.dart`,
/// `unknown_native_values_test.dart`, `zoneless_dates_test.dart`, `custom_attribute_numbers_test.dart`); this file adds
/// what they leave open.
import 'dart:async';
import 'dart:convert';

import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:adapty_flutter/src/models/adapty_flow.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = MethodChannel('flutter.adapty.com/adapty');

/// Every call the SDK made to the mocked native side in the current test, in order.
final _calls = <MethodCall>[];

/// The reply of the mocked native side per method, as the JSON string it sends; a method not listed answers
/// `{"success": true}`.
final _replies = <String, String>{};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    _calls.clear();
    _replies.clear();
    _answerFromReplies();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null);
  });

  group('37916 dates of the contract: Z, +0000 and the fraction of 1 to 9 digits read as one instant', () {
    // The contract (`Date` of cross_platform.yaml): a fraction of 1 to 9 digits, and the zone `Z` or `+0000`.
    // iOS writes `.SSSZ`, Android passes the string of the backend on, such as `.727000+0000`.
    final instant = DateTime.utc(2026, 8, 24, 9, 34, 24, 727);
    final forms = <String, String>{
      'milliseconds with Z, as iOS writes it': '2026-08-24T09:34:24.727Z',
      'milliseconds with +0000': '2026-08-24T09:34:24.727+0000',
      'microseconds with +0000, as the backend writes it': '2026-08-24T09:34:24.727000+0000',
      'microseconds with Z': '2026-08-24T09:34:24.727000Z',
      'nanoseconds with Z': '2026-08-24T09:34:24.727000000Z',
      'nanoseconds with +0000': '2026-08-24T09:34:24.727000000+0000',
    };

    for (final entry in forms.entries) {
      test('${entry.key} is the same instant as the milliseconds with Z', () async {
        _replyProfile(accessLevel: _accessLevel(activatedAt: entry.value));

        final activatedAt = (await Adapty().getProfile()).accessLevels['premium']!.activatedAt;

        expect(activatedAt.isUtc, isTrue);
        expect(activatedAt.millisecondsSinceEpoch, instant.millisecondsSinceEpoch);
        expect(activatedAt.millisecond, 727);
        expect(activatedAt, instant);
      });
    }

    test('a fraction of one and of two digits keeps its value, the zone being Z or +0000', () async {
      for (final zone in ['Z', '+0000']) {
        _replyProfile(accessLevel: _accessLevel(activatedAt: '2026-08-24T09:34:24.7$zone'));
        final oneDigit = (await Adapty().getProfile()).accessLevels['premium']!.activatedAt;
        _replyProfile(accessLevel: _accessLevel(activatedAt: '2026-08-24T09:34:24.12$zone'));
        final twoDigits = (await Adapty().getProfile()).accessLevels['premium']!.activatedAt;

        expect(oneDigit, DateTime.utc(2026, 8, 24, 9, 34, 24, 700), reason: 'one digit, zone $zone');
        expect(twoDigits, DateTime.utc(2026, 8, 24, 9, 34, 24, 120), reason: 'two digits, zone $zone');
      }
    });

    test('a date with no fraction reads as the whole second, with Z and with +0000', () async {
      for (final date in ['2026-08-24T09:34:24Z', '2026-08-24T09:34:24+0000']) {
        _replyProfile(accessLevel: _accessLevel(activatedAt: date));

        final activatedAt = (await Adapty().getProfile()).accessLevels['premium']!.activatedAt;

        expect(activatedAt, DateTime.utc(2026, 8, 24, 9, 34, 24), reason: date);
        expect(activatedAt.isUtc, isTrue, reason: date);
      }
    });

    test('every date field of a profile reads the same, each written in another form', () async {
      final accessLevel = _accessLevel(activatedAt: '2026-08-24T09:34:24.727Z')
        ..['renewed_at'] = '2026-08-24T09:34:24.727+0000'
        ..['expires_at'] = '2026-08-24T09:34:24.727000+0000'
        ..['starts_at'] = '2026-08-24T09:34:24.727000Z'
        ..['unsubscribed_at'] = '2026-08-24T09:34:24.727000000+0000'
        ..['billing_issue_detected_at'] = '2026-08-24T09:34:24.727000000Z';
      final subscription = _subscription(activatedAt: '2026-08-24T09:34:24.727000+0000')
        ..['expires_at'] = '2026-08-24T09:34:24.727+0000';
      _replyProfile(accessLevel: accessLevel, subscription: subscription);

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

    test('a date a minute later in the same form differs by exactly that minute', () async {
      _replyProfile(
        accessLevel: _accessLevel(activatedAt: '2026-08-24T09:34:24.727+0000')
          ..['expires_at'] = '2026-08-24T09:35:24.727+0000',
      );

      final level = (await Adapty().getProfile()).accessLevels['premium']!;

      expect(level.expiresAt!.difference(level.activatedAt), const Duration(minutes: 1));
    });
  });

  group('37917 an enum value this version does not know decodes as a fallback and keeps the rest of the model', () {
    test('a product with an unknown payment mode, offer type, period unit and renewal type decodes whole', () async {
      final products = await _paywallProducts([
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
      final products = await _paywallProducts([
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

    test('every payment mode and period unit of the contract decodes as itself, not as the fallback', () async {
      const modes = {
        'pay_as_you_go': AdaptyPaymentMode.payAsYouGo,
        'pay_up_front': AdaptyPaymentMode.payUpFront,
        'free_trial': AdaptyPaymentMode.freeTrial,
      };
      const units = {
        'day': AdaptyPeriodUnit.day,
        'week': AdaptyPeriodUnit.week,
        'month': AdaptyPeriodUnit.month,
        'year': AdaptyPeriodUnit.year,
      };
      final products = await _paywallProducts([
        for (final mode in modes.keys) _product(id: 'mode-$mode', paymentMode: mode),
        for (final unit in units.keys) _product(id: 'unit-$unit', periodUnit: unit),
      ]);

      expect(
        products
            .where((p) => p.vendorProductId.startsWith('mode-'))
            .map((p) => p.subscription!.offer!.phases.single.paymentMode),
        modes.values,
      );
      expect(
        products.where((p) => p.vendorProductId.startsWith('unit-')).map((p) => p.subscription!.period.unit),
        units.values,
      );
    });

    test(
      'a profile with a store, an offer type and a cancellation reason this version has no word for keeps them',
      () async {
        final accessLevel = _accessLevel(activatedAt: '2026-08-24T09:34:24.727Z')
          ..['store'] = 'future_store'
          ..['active_introductory_offer_type'] = 'future_offer_type'
          ..['active_promotional_offer_type'] = 'future_promo_type'
          ..['cancellation_reason'] = 'future_reason'
          ..['future_key'] = 'a key this version does not read';
        final subscription = _subscription(activatedAt: '2026-08-24T09:34:24.727Z')
          ..['store'] = 'future_store'
          ..['active_introductory_offer_type'] = 'future_offer_type'
          ..['cancellation_reason'] = 'future_reason';
        _replyProfile(accessLevel: accessLevel, subscription: subscription);

        final profile = await Adapty().getProfile();

        final level = profile.accessLevels['premium']!;
        expect(level.store, 'future_store');
        expect(level.activeIntroductoryOfferType, 'future_offer_type');
        expect(level.activePromotionalOfferType, 'future_promo_type');
        expect(level.cancellationReason, 'future_reason');
        expect(level.isActive, isTrue);
        expect(level.vendorProductId, 'weekly.premium.599');
        expect(level.willRenew, isTrue);
        final kept = profile.subscriptions['weekly.premium.599']!;
        expect(kept.store, 'future_store');
        expect(kept.activeIntroductoryOfferType, 'future_offer_type');
        expect(kept.cancellationReason, 'future_reason');
        expect(profile.profileId, 'profile-id');
      },
    );
  });

  group('37918 prices and numeric custom attributes keep their value and their type through the bridge', () {
    // A price without a fraction (JPY) arrives as a whole JSON number, and one with a fraction as a decimal one.
    final prices = <String, num>{
      'a whole price (JPY 1200)': 1200,
      'a price with cents (USD 9.99)': 9.99,
      'a price with a fraction and thousands (1234.56)': 1234.56,
      'a large price with cents (99999999.99)': 99999999.99,
      'a large whole price (9007199254740991)': 9007199254740991,
      'a price of zero (a free trial phase)': 0,
      'a very small price (0.01)': 0.01,
    };

    for (final entry in prices.entries) {
      test('${entry.key} decodes as the same double', () async {
        final products = await _paywallProducts([_product(amount: entry.value)]);

        final amount = products.single.price.amount;
        expect(amount, isA<double>());
        expect(amount, entry.value.toDouble());
      });

      test('${entry.key} goes back to the native side as the same number, not as a string', () async {
        final product = (await _paywallProducts([_product(amount: entry.value)])).single;
        _calls.clear();
        _replies['make_purchase'] = jsonEncode({
          'success': {'type': 'user_cancelled'},
        });

        await Adapty().makePurchase(product: product);

        final sent = _request('make_purchase')['product']['price']['amount'];
        expect(sent, isA<num>());
        expect(sent, entry.value.toDouble());
      });
    }

    test('a price of a product bought from a flow is read the same way as the one of getPaywallProducts', () async {
      final flow = await _getFlow();
      final price = {
        'amount': 1234.56,
        'currency_code': 'JPY',
        'currency_symbol': '¥',
        'localized_string': '¥1,234.56',
      };
      _replies['get_paywall_products'] = jsonEncode({
        'success': [_product(amount: 1234.56)..['price'] = price],
      });

      final product = (await Adapty().getPaywallProducts(flow: flow)).single;

      expect(product.price.amount, 1234.56);
      expect(product.price.currencyCode, 'JPY');
      expect(product.price.localizedString, '¥1,234.56');
    });

    test('numeric custom attributes of updateProfile go out as JSON numbers with their value', () async {
      final params = AdaptyProfileParametersBuilder()
        ..setCustomDoubleAttribute(30, 'whole')
        ..setCustomDoubleAttribute(9.99, 'cents')
        ..setCustomDoubleAttribute(1234.56, 'thousands')
        ..setCustomDoubleAttribute(1e15, 'large')
        ..setCustomDoubleAttribute(-0.5, 'negative')
        ..setCustomDoubleAttribute(0.1 + 0.2, 'binary')
        ..setCustomStringAttribute('30', 'text');

      await Adapty().updateProfile(params.build());

      final attributes = _request('update_profile')['params']['custom_attributes'] as Map<String, dynamic>;
      expect(attributes, {
        'whole': 30.0,
        'cents': 9.99,
        'thousands': 1234.56,
        'large': 1e15,
        'negative': -0.5,
        'binary': 0.1 + 0.2,
        'text': '30',
      });
      expect(attributes['whole'], isA<num>());
      expect(attributes['large'], isA<num>());
      expect(attributes['text'], isA<String>());
    });

    test('the wire form of a whole number attribute stays a number, `30.0`, not `"30"`', () async {
      await Adapty().updateProfile((AdaptyProfileParametersBuilder()..setCustomDoubleAttribute(30, 'whole')).build());

      final raw = _calls.singleWhere((call) => call.method == 'update_profile').arguments as String;
      expect(raw, contains('"whole":30.0'));
      expect(raw, isNot(contains('"whole":"')));
    });

    test('fractional and large numbers among the custom attributes of a profile come as the same double', () async {
      _replyProfile(
        accessLevel: _accessLevel(activatedAt: '2026-08-24T09:34:24.727Z'),
        customAttributes: {'cents': 9.99, 'thousands': 1234.56, 'large': 1e15, 'negative': -0.5, 'whole': 30},
      );

      final attributes = (await Adapty().getProfile()).customAttributes;

      expect(attributes, {'cents': 9.99, 'thousands': 1234.56, 'large': 1e15, 'negative': -0.5, 'whole': 30.0});
      expect(attributes.values.every((value) => value is double), isTrue);
    });
  });

  group('37926 a method the native side does not have fails the call with an error of the plugin', () {
    // The channel answers a method it has no handler for with `MissingPluginException`, as the native side does for a
    // method newer than its pin; here no handler is set, which is the same answer.
    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null);
    });

    final calls = <(String, Future<Object?> Function())>[
      ('get_profile', () => Adapty().getProfile()),
      ('preload_flows', () => Adapty().preloadFlows(placementIds: ['placement-id'])),
      ('show_store_messages', () => Adapty().showStoreMessages()),
      ('logout', () => Adapty().logout()),
    ];

    for (final (method, call) in calls) {
      test('$method completes with an AdaptyError that names the method, and nothing escapes', () async {
        final uncaught = <Object>[];
        late Object error;
        await runZonedGuarded(() async {
          try {
            await call();
            fail('the call completed');
          } on TestFailure {
            rethrow;
          } catch (e) {
            error = e;
          }
          await pumpEventQueue();
        }, (e, _) => uncaught.add(e));

        expect(
          error,
          isA<AdaptyError>()
              .having((e) => e.code, 'code', AdaptyErrorCode.internalPluginError)
              .having((e) => e.message, 'message', 'Internal plugin error in Adapty.$method()')
              .having((e) => e.detail, 'detail', allOf(contains('MissingPluginException'), contains(method))),
        );
        expect(uncaught, isEmpty);
      });
    }

    test('the error is of the call: the next call, once the native side answers, succeeds', () async {
      await expectLater(Adapty().getProfile(), throwsA(isA<AdaptyError>()));

      _answerFromReplies();
      _replyProfile(accessLevel: _accessLevel(activatedAt: '2026-08-24T09:34:24.727Z'));

      expect((await Adapty().getProfile()).profileId, 'profile-id');
    });

    test('a method the native side throws MissingPluginException for is the same error', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        _channel,
        (call) async => throw MissingPluginException('No implementation found for method ${call.method}'),
      );

      await expectLater(
        Adapty().showStoreMessages(),
        throwsA(
          isA<AdaptyError>()
              .having((e) => e.code, 'code', AdaptyErrorCode.internalPluginError)
              .having((e) => e.detail, 'detail', contains('show_store_messages')),
        ),
      );
    });
  });

  group('37919 the code, the message and the detail of a native error reach the app, also for an unknown code', () {
    // 3201 and 3202 are the iOS codes of 4.2+ that an older wrapper has no name for; here they have constants, so they
    // stand next to codes no version names.
    const codes = [3201, 3202, 3203, 4999, 99999, 0];

    for (final code in codes) {
      test('get_profile with code $code keeps the code, the message and the detail', () async {
        _replyError(
          'get_profile',
          code: code,
          message: 'Native message of $code (unknown code)',
          detail: 'detail of $code',
        );

        await expectLater(
          Adapty().getProfile(),
          throwsA(
            isA<AdaptyError>()
                .having((e) => e.code, 'code', code)
                .having((e) => e.message, 'message', 'Native message of $code (unknown code)')
                .having((e) => e.detail, 'detail', 'detail of $code'),
          ),
        );
      });
    }

    test('an error without a detail has a null detail, and one with a message of non-ASCII text keeps it', () async {
      _replyError('get_profile', code: 99999, message: 'Ошибка: недоступно ¥ ✓');

      await expectLater(
        Adapty().getProfile(),
        throwsA(
          isA<AdaptyError>()
              .having((e) => e.code, 'code', 99999)
              .having((e) => e.message, 'message', 'Ошибка: недоступно ¥ ✓')
              .having((e) => e.detail, 'detail', isNull),
        ),
      );
    });

    test('a view call with an unknown code keeps the code, the message and the detail', () async {
      _replies['adapty_ui_create_flow_view'] = jsonEncode({
        'success': {'id': 'view-id', 'placement_id': 'placement-id', 'variation_id': 'variation-id'},
      });
      final view = await AdaptyUI().createFlowView(flow: _flow());
      _replyError('adapty_ui_present_flow_view', code: 99999, message: 'Future error', detail: 'Future detail');

      Matcher unknownError() => throwsA(
        isA<AdaptyError>()
            .having((e) => e.code, 'code', 99999)
            .having((e) => e.message, 'message', 'Future error')
            .having((e) => e.detail, 'detail', 'Future detail'),
      );
      await expectLater(AdaptyUI().presentFlowView(view), unknownError());
      await expectLater(view.present(), unknownError());
    });

    test('an unknown code does not stop the next call', () async {
      _replyError('get_profile', code: 99999, message: 'Future error');
      await expectLater(Adapty().getProfile(), throwsA(isA<AdaptyError>()));

      _replyProfile(accessLevel: _accessLevel(activatedAt: '2026-08-24T09:34:24.727Z'));

      expect((await Adapty().getProfile()).profileId, 'profile-id');
    });

    test(
      'an unknown code in an error event of a flow reaches the observer with the code, the message and the detail',
      () async {
        final observer = _ErrorObserver();
        AdaptyUI().setFlowsEventsObserver(observer);
        Adapty().setupAfterHotRestart();
        addTearDown(() => _channel.setMethodCallHandler(null));

        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
          _channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(
              'flow_view_did_receive_error',
              jsonEncode({
                'view': {'id': 'view-id', 'placement_id': 'placement-id', 'variation_id': 'variation-id'},
                'error': {'adapty_code': 99999, 'message': 'Future error', 'detail': 'Future detail'},
              }),
            ),
          ),
          (_) {},
        );
        await pumpEventQueue();

        expect(observer.errors, hasLength(1));
        expect(observer.errors.single.code, 99999);
        expect(observer.errors.single.message, 'Future error');
        expect(observer.errors.single.detail, 'Future detail');
      },
    );
  });
}

class _ErrorObserver extends AdaptyUIFlowsEventsObserver {
  final errors = <AdaptyError>[];

  @override
  void flowViewDidReceiveError(AdaptyUIFlowView view, AdaptyError error) => errors.add(error);

  @override
  void flowViewDidFinishPurchase(
    AdaptyUIFlowView view,
    AdaptyPaywallProduct product,
    AdaptyPurchaseResult purchaseResult,
  ) {}

  @override
  void flowViewDidFinishRestore(AdaptyUIFlowView view, AdaptyProfile profile) {}
}

/// Answers each call from [_replies] and records it in [_calls].
void _answerFromReplies() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
    _calls.add(call);
    return _replies[call.method] ?? jsonEncode({'success': true});
  });
}

/// The decoded arguments of the only call made to [method].
Map<String, dynamic> _request(String method) =>
    _calls.where((call) => call.method == method).map((call) => jsonDecode(call.arguments as String)).single;

void _replyError(String method, {required int code, required String message, String? detail}) {
  _replies[method] = jsonEncode({
    'error': {'adapty_code': code, 'message': message, if (detail != null) 'detail': detail},
  });
}

void _replyProfile({
  required Map<String, dynamic> accessLevel,
  Map<String, dynamic>? subscription,
  Map<String, dynamic>? customAttributes,
}) {
  _replies['get_profile'] = jsonEncode({
    'success': {
      'profile_id': 'profile-id',
      'segment_hash': 'segment-hash',
      'timestamp': 1760436000000,
      'is_test_user': false,
      'paid_access_levels': {'premium': accessLevel},
      if (subscription != null) 'subscriptions': {'weekly.premium.599': subscription},
      if (customAttributes != null) 'custom_attributes': customAttributes,
    },
  });
}

Map<String, dynamic> _accessLevel({required String activatedAt}) => {
  'id': 'premium',
  'is_active': true,
  'vendor_product_id': 'weekly.premium.599',
  'store': 'app_store',
  'activated_at': activatedAt,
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

/// Decodes [products] as the reply of `get_paywall_products`.
Future<List<AdaptyPaywallProduct>> _paywallProducts(List<Map<String, dynamic>> products) async {
  final flow = await _getFlow();
  _replies['get_paywall_products'] = jsonEncode({'success': products});
  return Adapty().getPaywallProducts(flow: flow);
}

Future<AdaptyFlow> _getFlow() {
  _replies['get_flow'] = jsonEncode({
    'success': {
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
      'variations': [
        {
          'paywall_id': 'paywall-id',
          'paywall_name': 'Paywall',
          'variation_id': 'variation-id',
          'products': <dynamic>[],
        },
      ],
      'response_created_at': 0,
    },
  });
  return Adapty().getFlow(placementId: 'placement-id');
}

AdaptyFlow _flow() => AdaptyFlowJSONBuilder.fromJsonValue({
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
  'variations': <dynamic>[],
  'response_created_at': 0,
});

/// A yearly subscription of the iOS SDK with an introductory offer of one free week: each of [offerType],
/// [paymentMode], [periodUnit] and [renewalType] carries the value under test, and [amount] is the price.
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
