// What `AdaptyUIFlowPlatformView` gives the native side for the localization of a flow, and how long the runtime keeps
// the resolver of a custom strategy: from the creation of the widget to its removal, answering with the strategy the
// widget has when the native side asks.
import 'dart:convert';

import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:adapty_flutter/src/models/adapty_flow.dart';
import 'package:adapty_flutter/src/runtime/adapty_platform_info.dart';
import 'package:adapty_flutter/src/runtime/adapty_runtime.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_platform_views.dart';
import 'support/test_platform_info.dart';
import 'support/test_runtime.dart';

const _source = AdaptyUILocalizationSource(locales: ['en', 'de', 'fr'], defaultLocale: 'en');

void main() {
  late AdaptyRuntime runtime;

  setUp(() => runtime = installTestRuntime(platform: _uiKit, resolverToken: 'tok'));

  Map<String, dynamic> params(FakePlatformViews views) =>
      jsonDecode(views.created.single.params! as String) as Map<String, dynamic>;

  testWidgets('the widget sends the same localization arguments', (tester) async {
    final views = FakePlatformViews.install(tester);

    await tester.pumpWidget(
      _hosted(
        AdaptyUIFlowPlatformView(
          flow: _flow(),
          preferredLocales: const [' pt-BR', 'en'],
          localizationStrategy: AdaptyUILocalizationStrategy.custom(
            (preferred, source) => null,
            fallbackResolver: AdaptyUILocalizationResolver.system,
          ),
        ),
      ),
    );

    expect(params(views)['preferred_locales'], [' pt-BR', 'en']);
    expect(params(views)['localization_strategy'], {'resolver': 'system', 'custom_id': 'flutter_tok_0'});
    expect(params(views), isNot(contains('locale')));
  });

  testWidgets('a widget with the default strategy sends auto', (tester) async {
    final views = FakePlatformViews.install(tester);

    await tester.pumpWidget(_hosted(AdaptyUIFlowPlatformView(flow: _flow(), preferredLocales: const [])));

    expect(params(views)['preferred_locales'], isEmpty);
    expect(params(views)['localization_strategy'], {'resolver': 'auto'});
  });

  testWidgets('a custom resolver lives as long as the widget', (tester) async {
    FakePlatformViews.install(tester);
    final resolvers = runtime.ui.localizationResolvers;

    await tester.pumpWidget(_hosted(_widget(AdaptyUILocalizationStrategy.custom((preferred, source) => 'de'))));
    expect(resolvers.length, 1);

    await tester.pumpWidget(const SizedBox());
    expect(resolvers.length, 0);
  });

  testWidgets('the resolver is removed from the runtime it was registered in', (tester) async {
    FakePlatformViews.install(tester);
    final registeredIn = runtime;

    await tester.pumpWidget(_hosted(_widget(AdaptyUILocalizationStrategy.custom((preferred, source) => 'de'))));
    expect(registeredIn.ui.localizationResolvers.length, 1);
    final other = installTestRuntime(platform: _uiKit, resolverToken: 'other');
    await tester.pumpWidget(const SizedBox());

    expect(registeredIn.ui.localizationResolvers.length, 0);
    expect(other.ui.localizationResolvers.length, 0);
  });

  testWidgets("the widget's current resolver answers after a rebuild", (tester) async {
    final views = FakePlatformViews.install(tester);
    final resolvers = runtime.ui.localizationResolvers;
    const id = 'flutter_tok_0';

    Future<String?> ask() async => resolvers.resolverFor(id)!(const ['fr'], _source);

    await tester.pumpWidget(_hosted(_widget(AdaptyUILocalizationStrategy.custom((preferred, source) => 'a'))));
    expect((params(views)['localization_strategy'] as Map<String, dynamic>)['custom_id'], id);
    expect(await ask(), 'a');

    await tester.pumpWidget(_hosted(_widget(AdaptyUILocalizationStrategy.custom((preferred, source) => 'b'))));
    expect(await ask(), 'b');

    await tester.pumpWidget(_hosted(_widget(AdaptyUILocalizationStrategy.system)));
    expect(await ask(), isNull);

    await tester.pumpWidget(_hosted(_widget(AdaptyUILocalizationStrategy.custom((preferred, source) => 'c'))));
    expect(await ask(), 'c');

    expect(views.created, hasLength(1));
    expect(resolvers.length, 1);
  });

  testWidgets('a widget created with a built-in strategy sends no custom id and ignores a later custom strategy', (
    tester,
  ) async {
    final views = FakePlatformViews.install(tester);
    final resolvers = runtime.ui.localizationResolvers;

    await tester.pumpWidget(_hosted(_widget(AdaptyUILocalizationStrategy.legacy)));
    expect(resolvers.length, 0);
    expect(params(views)['localization_strategy'], {'resolver': 'legacy'});

    await tester.pumpWidget(_hosted(_widget(AdaptyUILocalizationStrategy.custom((preferred, source) => 'de'))));
    expect(resolvers.length, 0);
    expect(views.created, hasLength(1));
  });
}

const _uiKit = TestPlatformInfo(isIOS: false, isAndroid: false, viewKind: AdaptyPlatformViewKind.uiKit, logTag: 'i');

Widget _hosted(Widget view) => Directionality(textDirection: TextDirection.ltr, child: view);

/// The same widget each time, so that pumping it again rebuilds the state instead of creating a new one.
Widget _widget(AdaptyUILocalizationStrategy strategy) => AdaptyUIFlowPlatformView(
  key: const ValueKey('flow'),
  flow: _flow(),
  preferredLocales: const ['fr'],
  localizationStrategy: strategy,
);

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
