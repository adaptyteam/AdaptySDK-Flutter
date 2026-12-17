// How the start payload of a flow goes out: under `start_payload` of the request `AdaptyUI().createFlowView()` sends
// and of the creation params of `AdaptyUIFlowPlatformView`, as given, on iOS and on Android, and left out when there is
// none. A payload JSON can't carry fails `createFlowView` with `wrongParam` before anything is sent, and fails the
// build of the widget. Another payload on a mounted widget keeps its native view; a new key creates a new one.
import 'dart:convert';

import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:adapty_flutter/src/models/adapty_flow.dart';
import 'package:adapty_flutter/src/platform_views/adaptyui_flow_platform_view.dart';
import 'package:adapty_flutter/src/runtime/adapty_platform_info.dart';
import 'package:adapty_flutter/src/runtime/adapty_runtime.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_platform_views.dart';
import 'support/fake_transport.dart';
import 'support/test_platform_info.dart';
import 'support/test_runtime.dart';

const _method = 'adapty_ui_create_flow_view';

const _payload = <String, dynamic>{
  'source': 'onboarding',
  'step': 3,
  'ratio': 0.5,
  'trial': true,
  'coupon': null,
  'tags': ['new', 'promo'],
  'user': {'tier': 'gold', 'visits': 12},
};

const _ios = TestPlatformInfo(isIOS: true, isAndroid: false, viewKind: AdaptyPlatformViewKind.uiKit, logTag: 'i');
const _android = TestPlatformInfo(isIOS: false, isAndroid: true, viewKind: AdaptyPlatformViewKind.android, logTag: 'a');
const _host = TestPlatformInfo(isIOS: false, isAndroid: false, viewKind: AdaptyPlatformViewKind.none, logTag: 'h');

final _unencodable = <String, Map<String, dynamic>>{
  'a NaN': {'ratio': double.nan},
  'a nested map with an int key': {
    'nested': {1: 'x'},
  },
  'a plain object': {'object': Object()},
};

void main() {
  for (final (name, platform) in [('iOS', _ios), ('Android', _android)]) {
    group('on $name', () {
      late FakeTransport transport;
      late AdaptyRuntime runtime;

      setUp(() {
        transport = FakeTransport()..reply(_method, _view);
        runtime = installTestRuntime(transport: transport, platform: platform, resolverToken: 'tok');
      });

      Iterable<Map<String, dynamic>> requests() => transport.calls.where((call) => call.$1 == _method).map((c) => c.$2);

      test('a start payload goes out as given under start_payload', () async {
        await AdaptyUI().createFlowView(flow: _flow(), preferredLocales: const [], startPayload: _payload);

        expect(requests().single['start_payload'], _payload);
      });

      test('without a start payload the request has no start_payload', () async {
        await AdaptyUI().createFlowView(flow: _flow(), preferredLocales: const []);

        expect(requests().single, isNot(contains('start_payload')));
      });

      test('an empty start payload goes out as an empty object', () async {
        await AdaptyUI().createFlowView(flow: _flow(), preferredLocales: const [], startPayload: const {});

        expect(requests().single['start_payload'], <String, dynamic>{});
      });

      for (final MapEntry(key: what, value: payload) in _unencodable.entries) {
        test("a start payload that can't be encoded fails with wrongParam before anything is sent ($what)", () async {
          await expectLater(
            AdaptyUI().createFlowView(flow: _flow(), preferredLocales: const [], startPayload: payload),
            throwsA(
              isA<AdaptyError>()
                  .having((error) => error.code, 'code', AdaptyErrorCode.wrongParam)
                  .having((error) => error.message, 'message', 'Failed to encode start payload')
                  .having((error) => error.detail, 'detail', startsWith('Converting object')),
            ),
          );

          expect(transport.calls, isEmpty);
        });
      }

      test("a start payload that can't be encoded leaves no localization resolver registered", () async {
        await expectLater(
          AdaptyUI().createFlowView(
            flow: _flow(),
            preferredLocales: const [],
            localizationStrategy: AdaptyUILocalizationStrategy.custom((preferred, source) => null),
            startPayload: {'ratio': double.nan},
          ),
          throwsA(isA<AdaptyError>().having((error) => error.code, 'code', AdaptyErrorCode.wrongParam)),
        );

        expect(transport.calls, isEmpty);
        expect(runtime.ui.localizationResolvers.length, 0);

        // No resolver id was drawn for the failed call: the next custom call still gets the first one.
        await AdaptyUI().createFlowView(
          flow: _flow(),
          preferredLocales: const [],
          localizationStrategy: AdaptyUILocalizationStrategy.custom((preferred, source) => null),
        );
        expect(requests().single['localization_strategy'], {'resolver': 'auto', 'custom_id': 'flutter_tok_0'});
      });

      testWidgets('the widget sends the start payload in its creation params', (tester) async {
        final views = FakePlatformViews.install(tester);

        await tester.pumpWidget(
          _hosted(AdaptyUIFlowPlatformView(flow: _flow(), preferredLocales: const [], startPayload: _payload)),
        );

        final params = jsonDecode(views.created.single.params! as String) as Map<String, dynamic>;
        expect(params['start_payload'], _payload);
      });

      testWidgets('another start payload keeps the native view of a mounted widget, and a new key replaces it', (
        tester,
      ) async {
        final views = FakePlatformViews.install(tester);
        Widget view(Map<String, dynamic> payload, {Key? key}) => _hosted(
          AdaptyUIFlowPlatformView(key: key, flow: _flow(), preferredLocales: const [], startPayload: payload),
        );
        Object? payloadOf(int index) =>
            (jsonDecode(views.created[index].params! as String) as Map<String, dynamic>)['start_payload'];

        await tester.pumpWidget(view({'step': 1}));
        await tester.pumpWidget(view({'step': 2}));

        expect(views.created, hasLength(1));
        expect(views.disposed, isEmpty);
        expect(payloadOf(0), {'step': 1});

        await tester.pumpWidget(view({'step': 2}, key: const ValueKey('another')));

        expect(views.created, hasLength(2));
        expect(views.disposed, [views.created.first.id]);
        expect(payloadOf(1), {'step': 2});
      });
    });
  }

  test('the creation params of the widget carry the start payload as createFlowView sends it', () async {
    final transport = FakeTransport()..reply(_method, _view);
    installTestRuntime(transport: transport, platform: _ios);
    await AdaptyUI().createFlowView(flow: _flow(), preferredLocales: const [], startPayload: _payload);
    final sent = transport.calls.where((call) => call.$1 == _method).single.$2;

    final withPayload = buildFlowPlatformViewCreationParams(
      flow: _flow(),
      preferredLocales: const [],
      androidEnableSafeArea: false,
      startPayload: _payload,
    );
    final withEmptyPayload = buildFlowPlatformViewCreationParams(
      flow: _flow(),
      preferredLocales: const [],
      androidEnableSafeArea: false,
      startPayload: const {},
    );
    final withoutPayload = buildFlowPlatformViewCreationParams(
      flow: _flow(),
      preferredLocales: const [],
      androidEnableSafeArea: false,
    );

    // Compared as they reach the native side, after the JSON both paths are encoded to.
    final widgetSends = jsonDecode(json.encode(withPayload)) as Map<String, dynamic>;
    expect(widgetSends['start_payload'], sent['start_payload']);
    expect(widgetSends['start_payload'], _payload);
    expect(withEmptyPayload, containsPair('start_payload', <String, dynamic>{}));
    expect(withoutPayload, isNot(contains('start_payload')));
  });

  // On the host there is no native view: the widget renders an empty SizedBox, after encoding its creation params.
  group('on the host', () {
    setUp(() => installTestRuntime(platform: _host));

    final rendersEmptyBox = find.descendant(of: find.byType(AdaptyUIFlowPlatformView), matching: find.byType(SizedBox));

    testWidgets("a start payload that can't be encoded fails the build of the widget", (tester) async {
      await tester.pumpWidget(
        _hosted(
          AdaptyUIFlowPlatformView(flow: _flow(), preferredLocales: const [], startPayload: {'ratio': double.nan}),
        ),
      );

      expect(tester.takeException(), isA<JsonUnsupportedObjectError>());
      expect(find.byType(ErrorWidget), findsOneWidget);
    });

    testWidgets('a start payload that can be encoded builds the widget', (tester) async {
      await tester.pumpWidget(
        _hosted(AdaptyUIFlowPlatformView(flow: _flow(), preferredLocales: const [], startPayload: _payload)),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(ErrorWidget), findsNothing);
      expect(rendersEmptyBox, findsOneWidget);
    });
  });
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
