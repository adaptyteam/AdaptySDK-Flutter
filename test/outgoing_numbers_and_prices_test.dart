/// Numbers cross the bridge in both directions with their value and their type: the numeric custom attributes of
/// `updateProfile` go out as JSON numbers, never as strings, and the prices of products come back as the same
/// double, whole or fractional. A numeric parameter of a flow analytics event reaches the observer as the number it
/// was sent as.
import 'dart:async';
import 'dart:convert';

import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_transport.dart';
import 'support/test_runtime.dart';

/// A flow with one paywall and no products, the reply of `get_flow`.
const _flow = {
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
    {'paywall_id': 'paywall-id', 'paywall_name': 'Paywall', 'variation_id': 'variation-id', 'products': <dynamic>[]},
  ],
  'response_created_at': 0,
};

/// A yearly product as Android reports it, with a price of [amount] in [currency].
Map<String, dynamic> _product(num amount, String currency, int index) => {
  'vendor_product_id': 'yearly.premium.$index',
  'adapty_product_id': 'adapty-yearly-$index',
  'access_level_id': 'premium',
  'product_type': 'annual',
  'paywall_product_index': index,
  'paywall_variation_id': 'variation-id',
  'paywall_ab_test_name': 'ab-test',
  'paywall_name': 'Paywall',
  'localized_description': 'Premium for a year',
  'localized_title': 'Premium',
  'price': {'amount': amount, 'currency_code': currency, 'currency_symbol': currency, 'localized_string': '$amount'},
  'subscription': {
    'base_plan_id': 'yearly-base',
    'renewal_type': 'autorenewable',
    'period': {'unit': 'year', 'number_of_units': 1},
    'localized_period': '1 year',
  },
};

class _AnalyticsObserver extends AdaptyUIFlowsEventsObserver {
  final events = <(String, Map<String, dynamic>)>[];

  @override
  void flowViewDidReceiveAnalyticEvent(AdaptyUIFlowView view, String name, Map<String, dynamic> params) =>
      events.add((name, params));

  @override
  void flowViewDidFinishPurchase(
    AdaptyUIFlowView view,
    AdaptyPaywallProduct product,
    AdaptyPurchaseResult purchaseResult,
  ) {}

  @override
  void flowViewDidFinishRestore(AdaptyUIFlowView view, AdaptyProfile profile) {}

  @override
  void flowViewDidReceiveError(AdaptyUIFlowView view, AdaptyError error) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeTransport fake;

  setUp(() {
    fake = FakeTransport();
    installTestRuntime(transport: fake);
  });

  group('the custom attributes of updateProfile', () {
    Future<Map<String, dynamic>> sentAttributes(void Function(AdaptyProfileParametersBuilder) fill) async {
      final builder = AdaptyProfileParametersBuilder();
      fill(builder);
      await Adapty().updateProfile(builder.build());

      final request = fake.calls.singleWhere((call) => call.$1 == 'update_profile').$2;
      return (request['params'] as Map<String, dynamic>)['custom_attributes'] as Map<String, dynamic>;
    }

    test('a fractional and a whole number go out as JSON numbers with their value', () async {
      final attributes = await sentAttributes(
        (builder) => builder
          ..setCustomDoubleAttribute(72.5, 'weight')
          ..setCustomDoubleAttribute(30, 'age'),
      );

      expect(attributes['weight'], isA<num>());
      expect(attributes['weight'], 72.5);
      expect(attributes['age'], isA<num>());
      expect(attributes['age'], 30);
    });

    test('a number is not turned into its text, and a text is not turned into a number', () async {
      final attributes = await sentAttributes(
        (builder) => builder
          ..setCustomDoubleAttribute(72.5, 'weight')
          ..setCustomStringAttribute('72.5', 'weight_text'),
      );

      expect(attributes['weight'], isNot(isA<String>()));
      expect(attributes['weight_text'], '72.5');
      expect(attributes['weight_text'], isA<String>());
    });

    test('large, small and negative numbers keep their value', () async {
      final attributes = await sentAttributes(
        (builder) => builder
          ..setCustomDoubleAttribute(1234.56, 'thousands')
          ..setCustomDoubleAttribute(99999999.99, 'large')
          ..setCustomDoubleAttribute(-0.5, 'negative')
          ..setCustomDoubleAttribute(0.1, 'tenth'),
      );

      expect(attributes, {'thousands': 1234.56, 'large': 99999999.99, 'negative': -0.5, 'tenth': 0.1});
    });
  });

  group('the prices of products', () {
    Future<List<AdaptyPaywallProduct>> productsWithPrices(List<(num, String)> prices) async {
      fake.reply('get_flow', _flow);
      final flow = await Adapty().getFlow(placementId: 'placement-id');
      fake.reply('get_paywall_products', [
        for (final (index, price) in prices.indexed) _product(price.$1, price.$2, index),
      ]);
      return Adapty().getPaywallProducts(flow: flow);
    }

    test('a price with a fraction decodes as the same double', () async {
      final products = await productsWithPrices([(9.99, 'USD'), (1234.56, 'USD'), (99999999.99, 'USD')]);

      expect(products.map((product) => product.price.amount), [9.99, 1234.56, 99999999.99]);
    });

    test('a price without a fraction, as in yen, decodes as the same amount', () async {
      final products = await productsWithPrices([(1200, 'JPY')]);

      expect(products.single.price.amount, 1200);
      expect(products.single.price.currencyCode, 'JPY');
    });

    test('a whole price sent as 1200.0 decodes as the same amount', () async {
      fake.reply('get_flow', _flow);
      final flow = await Adapty().getFlow(placementId: 'placement-id');
      final product = jsonEncode(_product(1200, 'JPY', 0)).replaceFirst('"amount":1200,', '"amount":1200.0,');
      fake.reply('get_paywall_products', [jsonDecode(product)]);

      final products = await Adapty().getPaywallProducts(flow: flow);

      expect(products.single.price.amount, 1200);
    });
  });

  group('a numeric parameter of a flow analytics event', () {
    test('reaches the observer as the number it was sent as', () async {
      final observer = _AnalyticsObserver();
      AdaptyUI().setFlowsEventsObserver(observer);
      addTearDown(() => AdaptyUI().setFlowsEventsObserver(null));

      await fake.deliver('flow_view_did_receive_analytic_event', {
        'view': {'id': 'view-id', 'placement_id': 'placement-id', 'variation_id': 'variation-id'},
        'name': 'flow_screen_showed',
        'params': {'screen_order': 3, 'price': 9.99, 'screen_id': 'screen-3'},
      });

      final (name, params) = observer.events.single;
      expect(name, 'flow_screen_showed');
      expect(params['screen_order'], isA<int>());
      expect(params['screen_order'], 3);
      expect(params['price'], 9.99);
      expect(params['screen_id'], 'screen-3');
    });
  });
}
