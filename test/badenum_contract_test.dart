/// What the SDK does with a reply of the native side that is odd but not broken: a date in each form the contract
/// allows, a value of an enum this version does not know, numbers with a fraction or of a large size, a call the native
/// side has no method for, and an error code this version has no name for. One group per case of the bridge decoding
/// checks, named by its case id, so `flutter test --plain-name 37917 test/badenum_contract_test.dart` runs one case.
///
/// - 37916: the three date forms of the contract read as one instant
/// - 37917: an unknown enum value decodes as a fallback and the rest of the model is kept
/// - 37918: prices and numeric custom attributes keep their value and their type through the bridge
/// - 37926: the error 2006 the native side answers to a method it has no name for reaches the app, which keeps working
/// - 37919: the code, the message and the detail of a native error reach the app, also for an unknown code
///
/// The case ids are those of the QA test catalogue (Allure / TestOps). This file is layer 1 of those cases, the Dart
/// side against a mocked channel; what needs a native SDK or a device (the native half of 37919, the flow analytics
/// event the native side builds in 37918) belongs to the device layer.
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

    // The profile has no payment mode, so the case's profile step is the unknown `renewal_type` key (not in the
    // model, ignored); the string fields passing through raw are extra to the case.
    test(
      'a profile with an unknown renewal_type key is returned whole, and its store, offer types and reason pass through',
      () async {
        final accessLevel = _accessLevel(activatedAt: '2026-08-24T09:34:24.727Z')
          ..['renewal_type'] = 'new_type'
          ..['store'] = 'future_store'
          ..['active_introductory_offer_type'] = 'future_offer_type'
          ..['active_promotional_offer_type'] = 'future_promo_type'
          ..['cancellation_reason'] = 'future_reason'
          ..['future_key'] = 'a key this version does not read';
        final subscription = _subscription(activatedAt: '2026-08-24T09:34:24.727Z')
          ..['renewal_type'] = 'new_type'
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
    // The case's third step, a flow analytics event with a numeric parameter, has its own test below.
    const goesBack = <num>[1200, 9.99, 99999999.99];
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

      // The case does not buy anything; the way back is pinned for a whole, a cents and a large price only, the
      // mechanism being the one `unknown_store_values_test.dart` pins ("goes back to makePurchase as it arrived").
      if (goesBack.contains(entry.value)) {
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
    }

    test('numeric custom attributes of updateProfile go out as JSON numbers with their value', () async {
      final params = AdaptyProfileParametersBuilder()
        ..setCustomDoubleAttribute(72.5, 'weight')
        ..setCustomDoubleAttribute(30, 'age')
        ..setCustomDoubleAttribute(9.99, 'cents')
        ..setCustomDoubleAttribute(1234.56, 'thousands')
        ..setCustomDoubleAttribute(1e15, 'large')
        ..setCustomDoubleAttribute(-0.5, 'negative')
        ..setCustomDoubleAttribute(0.1 + 0.2, 'binary')
        ..setCustomStringAttribute('30', 'text');

      await Adapty().updateProfile(params.build());

      final attributes = _request('update_profile')['params']['custom_attributes'] as Map<String, dynamic>;
      expect(attributes, {
        'weight': 72.5,
        'age': 30.0,
        'cents': 9.99,
        'thousands': 1234.56,
        'large': 1e15,
        'negative': -0.5,
        'binary': 0.1 + 0.2,
        'text': '30',
      });
      expect(attributes['age'], isA<num>());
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

    test('a numeric parameter of a flow analytics event reaches the observer as the same number', () async {
      final observer = _EventObserver();
      AdaptyUI().setFlowsEventsObserver(observer);

      await _deliver('flow_view_did_receive_analytic_event', {
        'view': {'id': 'view-id', 'placement_id': 'placement-id', 'variation_id': 'variation-id'},
        'name': 'flow_screen_showed',
        'params': {'screen_order': 2, 'price': 9.99, 'screen_id': 'screen-2'},
      });

      expect(observer.analyticEvents, hasLength(1));
      final (name, params) = observer.analyticEvents.single;
      expect(name, 'flow_screen_showed');
      expect(params, {'screen_order': 2, 'price': 9.99, 'screen_id': 'screen-2'});
      expect(params['screen_order'], isA<int>());
      expect(params['price'], isA<num>());
    });
  });

  group('37926 a method the native side has no name for: the error 2006 reaches the app, which keeps working', () {
    // Both natives route every method name to their cross-platform executor and always reply with a JSON string, never
    // with `notImplemented` (AdaptyFlutterPlugin.kt `onMethodCall`, SwiftAdaptyFlutterPlugin.swift `handle`). For a
    // method newer than the native pin the reply is the error 2006. The executors are in the native packages, so the
    // replies are built here by hand, after their sources:
    // - Android (4.4.2, `AdaptyCallHandler.kt`: `else -> onResult(methodNotFoundError(method))` line 104,
    //   `methodNotFoundError` lines 710-711): message `Method <name> not found`, no detail.
    // - iOS (4.4.1): `AdaptyPlugin+AdaptyJsonData.swift:30-37` catches `AdaptyPluginInternalError.unknownRequest`
    //   (`Request.swift:87-90`) and builds `AdaptyPluginError.decodingFailed` (`AdaptyPluginError.swift:54-66`): message
    //   `Decoding failed: <error.localizedDescription>`, detail
    //   `AdaptyPluginError.decodingFailed: Decoding failed unknownRequest("<name>")`. The tail of the message is the
    //   Foundation text of an `any Error`, which source reading does not give (the enum's own `localizedDescription`
    //   is not reached through `any Error`), so the test sends a plausible tail and asserts the stable prefix only.
    final unknownMethodReplies = <(String, String, Matcher, String?, Future<Object?> Function())>[
      (
        'show_store_messages',
        'Method show_store_messages not found',
        equals('Method show_store_messages not found'),
        null,
        () => Adapty().showStoreMessages(),
      ),
      (
        'preload_flows',
        "Decoding failed: The operation couldn't be completed. (AdaptyPlugin.AdaptyPluginInternalError error 0.)",
        startsWith('Decoding failed: '),
        'AdaptyPluginError.decodingFailed: Decoding failed unknownRequest("preload_flows")',
        () => Adapty().preloadFlows(placementIds: ['placement-id']),
      ),
    ];

    for (final (method, message, messageMatcher, detail, call) in unknownMethodReplies) {
      test('$method answered with 2006 fails with that error, message and detail kept, nothing escapes', () async {
        _replyError(method, code: 2006, message: message, detail: detail);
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
              .having((e) => e.code, 'code', AdaptyErrorCode.decodingFailed)
              .having((e) => e.message, 'message', messageMatcher)
              .having((e) => e.detail, 'detail', detail),
        );
        expect(uncaught, isEmpty);
      });
    }

    test('after the 2006 reply the process is alive: the next calls work', () async {
      _replyError('show_store_messages', code: 2006, message: 'Method show_store_messages not found');
      await expectLater(Adapty().showStoreMessages(), throwsA(isA<AdaptyError>().having((e) => e.code, 'code', 2006)));
      _replyProfile(accessLevel: _accessLevel(activatedAt: '2026-08-24T09:34:24.727Z'));

      expect((await Adapty().getProfile()).profileId, 'profile-id');
      await Adapty().logout();
    });

    // Not the native reply of the case: with no native plugin behind the channel at all (an engine without the plugin)
    // the channel itself throws `MissingPluginException`, and `MethodChannelTransport` must turn it into an error of the
    // call. The same holds for a native handler that throws it.
    group('no plugin behind the channel (MissingPluginException, not the native reply)', () {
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

      test('a handler that throws MissingPluginException gives the same error', () async {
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
  });

  group('37919 the code, the message and the detail of a native error reach the app, also for an unknown code', () {
    // The codes the case names, each on the call that raises it, next to codes no version names. 2003 has a constant
    // (`badRequest`) and so do 3201 and 3202; 3020 (logout of an anonymous profile) has none.
    final named = <(String, int, Future<Object?> Function(AdaptyPaywallProduct))>[
      ('get_flow', AdaptyErrorCode.badRequest, (_) => Adapty().getFlow(placementId: 'no_such_placement')),
      ('logout', 3020, (_) => Adapty().logout()),
      ('make_purchase', AdaptyErrorCode.operationInProgress, (product) => Adapty().makePurchase(product: product)),
    ];

    for (final (method, code, call) in named) {
      test('$method answered with the named code $code keeps the code, the message and the detail', () async {
        final product = (await _paywallProducts([_product()])).single;
        _replyError(method, code: code, message: 'Native message of $code', detail: 'detail of $code');

        await expectLater(
          call(product),
          throwsA(
            isA<AdaptyError>()
                .having((e) => e.code, 'code', code)
                .having((e) => e.message, 'message', 'Native message of $code')
                .having((e) => e.detail, 'detail', 'detail of $code'),
          ),
        );
      });
    }

    // A cancelled purchase is no error: it is the result `user_cancelled`, pinned by `unknown_store_values_test.dart`.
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
        final observer = _EventObserver();
        AdaptyUI().setFlowsEventsObserver(observer);

        await _deliver('flow_view_did_receive_error', {
          'view': {'id': 'view-id', 'placement_id': 'placement-id', 'variation_id': 'variation-id'},
          'error': {'adapty_code': 99999, 'message': 'Future error', 'detail': 'Future detail'},
        });

        expect(observer.errors, hasLength(1));
        expect(observer.errors.single.code, 99999);
        expect(observer.errors.single.message, 'Future error');
        expect(observer.errors.single.detail, 'Future detail');
      },
    );
  });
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

/// Sends [eventName] with [payload] from the mocked native side to the SDK, as the native side invokes the channel.
Future<void> _deliver(String eventName, Map<String, dynamic> payload) async {
  Adapty().setupAfterHotRestart();
  addTearDown(() => _channel.setMethodCallHandler(null));
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
    _channel.name,
    const StandardMethodCodec().encodeMethodCall(MethodCall(eventName, jsonEncode(payload))),
    (_) {},
  );
  await pumpEventQueue();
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
