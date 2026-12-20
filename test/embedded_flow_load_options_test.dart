// How the load options of an embedded flow go out: `loadTimeout` and `preloadProducts` of `AdaptyUIFlowPlatformView`
// reach the native side under the keys and in the units `AdaptyUI().createFlowView()` sends them in, `load_timeout` in
// seconds and `preload_products` as a bool. With the defaults the creation params carry neither key, so the creation
// params of existing widgets stay as they were.
import 'dart:convert';

import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:adapty_flutter/src/models/adapty_flow.dart';
import 'package:adapty_flutter/src/platform_views/adaptyui_flow_platform_view.dart';
import 'package:adapty_flutter/src/runtime/adapty_platform_info.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_platform_views.dart';
import 'support/fake_transport.dart';
import 'support/test_platform_info.dart';
import 'support/test_runtime.dart';

const _method = 'adapty_ui_create_flow_view';

const _ios = TestPlatformInfo(isIOS: true, isAndroid: false, viewKind: AdaptyPlatformViewKind.uiKit, logTag: 'i');
const _android = TestPlatformInfo(isIOS: false, isAndroid: true, viewKind: AdaptyPlatformViewKind.android, logTag: 'a');

void main() {
  for (final (name, platform) in [('iOS', _ios), ('Android', _android)]) {
    group('on $name', () {
      setUp(() => installTestRuntime(platform: platform));

      Future<Map<String, dynamic>> creationParams(WidgetTester tester, AdaptyUIFlowPlatformView view) async {
        final views = FakePlatformViews.install(tester);
        await tester.pumpWidget(_hosted(view));
        return jsonDecode(views.created.single.params! as String) as Map<String, dynamic>;
      }

      testWidgets('a load timeout goes out under load_timeout, in seconds', (tester) async {
        final params = await creationParams(
          tester,
          AdaptyUIFlowPlatformView(
            flow: _flow(),
            preferredLocales: const [],
            loadTimeout: const Duration(milliseconds: 2500),
          ),
        );

        expect(params['load_timeout'], 2.5);
      });

      testWidgets('a load timeout goes out to the millisecond, as createFlowView sends it', (tester) async {
        final params = await creationParams(
          tester,
          AdaptyUIFlowPlatformView(
            flow: _flow(),
            preferredLocales: const [],
            loadTimeout: const Duration(microseconds: 1500),
          ),
        );

        expect(params['load_timeout'], 0.001);
      });

      testWidgets('preloadProducts goes out under preload_products', (tester) async {
        final params = await creationParams(
          tester,
          AdaptyUIFlowPlatformView(flow: _flow(), preferredLocales: const [], preloadProducts: true),
        );

        expect(params['preload_products'], true);
      });

      testWidgets('with the defaults the creation params carry neither key', (tester) async {
        final params = await creationParams(
          tester,
          AdaptyUIFlowPlatformView(flow: _flow(), preferredLocales: const []),
        );

        expect(params, isNot(contains('load_timeout')));
        expect(params, isNot(contains('preload_products')));
      });
    });
  }

  test(
    'with non-default options, the widget and createFlowView send the same load_timeout and preload_products',
    () async {
      final transport = FakeTransport()..reply(_method, _view);
      installTestRuntime(transport: transport, platform: _ios);

      await AdaptyUI().createFlowView(
        flow: _flow(),
        preferredLocales: const [],
        loadTimeout: const Duration(milliseconds: 2500),
        preloadProducts: true,
      );
      final sent = transport.calls.where((call) => call.$1 == _method).single.$2;

      final widgetParams = buildFlowPlatformViewCreationParams(
        flow: _flow(),
        preferredLocales: const [],
        androidEnableSafeArea: false,
        loadTimeout: const Duration(milliseconds: 2500),
        preloadProducts: true,
      );
      // Compared as they reach the native side, after the JSON both paths are encoded to.
      final widgetSends = jsonDecode(json.encode(widgetParams)) as Map<String, dynamic>;

      expect(widgetSends['load_timeout'], sent['load_timeout']);
      expect(widgetSends['preload_products'], sent['preload_products']);
      expect(widgetSends['load_timeout'], 2.5);
      expect(widgetSends['preload_products'], true);
    },
  );
}

Widget _hosted(Widget view) => Directionality(textDirection: TextDirection.ltr, child: view);

const _view = {'id': 'view-1', 'placement_id': 'placement-id', 'variation_id': 'variation-id'};

AdaptyFlow _flow() => AdaptyFlowJSONBuilder.fromJsonValue({
  'placement': {
    'developer_id': 'placement-id',
    'audience_name': 'Audience',
    'revision': 1,
    'ab_test_name': 'Experiment',
    'placement_audience_version_id': 'placement-audience-version-id',
  },
  'flow_id': 'flow-id',
  'flow_name': 'Flow',
  'variation_id': 'variation-id',
  'remote_configs': <dynamic>[],
  'variations': <dynamic>[],
  'ui_schema': {
    'layouts': [
      {'flow_layout_id': 'flow-layout-id'},
    ],
    'grids': <dynamic>[],
  },
  'response_created_at': 0,
});
