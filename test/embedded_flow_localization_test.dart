// What `AdaptyUIFlowPlatformView` gives the native side for the localization of a flow, and how long the runtime keeps
// the resolver of a custom strategy: from the creation of the widget to its removal, answering with the strategy the
// widget has when the native side asks.
import 'dart:async';
import 'dart:convert';

import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:adapty_flutter/src/models/adapty_flow.dart';
import 'package:adapty_flutter/src/runtime/adapty_platform_info.dart';
import 'package:adapty_flutter/src/runtime/adapty_runtime.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/capturing_log_sink.dart';
import 'support/fake_platform_views.dart';
import 'support/fake_transport.dart';
import 'support/test_platform_info.dart';
import 'support/test_runtime.dart';

final _source = AdaptyUILocalizationSource(locales: ['en', 'de', 'fr'], defaultLocale: 'en');

void main() {
  late AdaptyRuntime runtime;
  late FakeTransport fake;
  late CapturingLogSink log;

  setUp(() {
    fake = FakeTransport();
    log = CapturingLogSink();
    runtime = installTestRuntime(transport: fake, logSink: log, platform: _uiKit, resolverToken: 'tok');
  });

  List<Map<String, dynamic>> answers() => [
    for (final (method, arguments) in fake.calls)
      if (method == _answer) arguments,
  ];

  String customId(Map<String, dynamic> viewParams) =>
      (viewParams['localization_strategy'] as Map<String, dynamic>)['custom_id'] as String;

  Map<String, dynamic> paramsOf(({int id, String viewType, Object? params}) view) =>
      jsonDecode(view.params! as String) as Map<String, dynamic>;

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

  testWidgets('the ask event of an embedded widget reaches its resolver through the dispatcher', (tester) async {
    final savedLogLevel = AdaptyLogger.logLevel;
    addTearDown(() => AdaptyLogger.logLevel = savedLogLevel);
    AdaptyLogger.logLevel = AdaptyLogLevel.verbose;
    final views = FakePlatformViews.install(tester);
    final asked = <List<String>>[];

    await tester.pumpWidget(
      _hosted(
        _widget(
          AdaptyUILocalizationStrategy.custom((preferred, source) {
            asked.add([...preferred, ...source.locales]);
            return 'de';
          }),
        ),
      ),
    );
    final id = customId(params(views));

    await fake.deliver(_ask, _request(id));

    expect(asked, [
      ['fr', 'en', 'de', 'fr'],
    ]);
    expect(answers(), [
      {'event_id': 'hr_1', 'result': 'de'},
    ]);

    await tester.pumpWidget(const SizedBox());
    await fake.deliver(_ask, _request(id));

    expect(answers().last, {'event_id': 'hr_1'});
    expect(
      [
        for (final (level, message) in log.lines)
          if (level == AdaptyLogLevel.warn) message,
      ],
      [allOf(contains(id), contains('hr_1'))],
    );
  });

  testWidgets('a widget removed while its resolver is still thinking still sends the answer', (tester) async {
    final views = FakePlatformViews.install(tester);
    final choice = Completer<String?>();

    await tester.pumpWidget(
      _hosted(_widget(AdaptyUILocalizationStrategy.custom((preferred, source) => choice.future))),
    );
    final asked = fake.deliver(_ask, _request(customId(params(views))));
    await tester.pump();

    await tester.pumpWidget(const SizedBox());
    expect(runtime.ui.localizationResolvers.length, 0);
    choice.complete('de');
    await asked;

    expect(answers(), [
      {'event_id': 'hr_1', 'result': 'de'},
    ]);
  });

  testWidgets('a widget under a changed key is a new view with a new resolver id', (tester) async {
    final views = FakePlatformViews.install(tester);
    final resolvers = runtime.ui.localizationResolvers;
    Widget keyed(String key, String answer) => _hosted(
      AdaptyUIFlowPlatformView(
        key: ValueKey(key),
        flow: _flow(),
        preferredLocales: const ['fr'],
        localizationStrategy: AdaptyUILocalizationStrategy.custom((preferred, source) => answer),
      ),
    );

    await tester.pumpWidget(keyed('a', 'de'));
    await tester.pumpWidget(keyed('b', 'fr'));

    expect(views.created, hasLength(2));
    expect(customId(paramsOf(views.created[0])), 'flutter_tok_0');
    expect(customId(paramsOf(views.created[1])), 'flutter_tok_1');
    expect(resolvers.length, 1);
    expect(resolvers.resolverFor('flutter_tok_0'), isNull);
    expect(resolvers.resolverFor('flutter_tok_1'), isNotNull);

    await fake.deliver(_ask, _request('flutter_tok_0'));
    await fake.deliver(_ask, _request('flutter_tok_1'));

    expect(answers(), [
      {'event_id': 'hr_1'},
      {'event_id': 'hr_1', 'result': 'fr'},
    ]);
  });

  testWidgets('two embedded widgets each answer with their own resolver', (tester) async {
    final views = FakePlatformViews.install(tester);

    await tester.pumpWidget(
      _hosted(
        Column(
          children: [
            Expanded(
              child: AdaptyUIFlowPlatformView(
                key: const ValueKey('one'),
                flow: _flow(),
                preferredLocales: const ['fr'],
                localizationStrategy: AdaptyUILocalizationStrategy.custom((preferred, source) => 'de'),
              ),
            ),
            Expanded(
              child: AdaptyUIFlowPlatformView(
                key: const ValueKey('two'),
                flow: _flow(),
                preferredLocales: const ['fr'],
                localizationStrategy: AdaptyUILocalizationStrategy.custom((preferred, source) => 'fr'),
              ),
            ),
          ],
        ),
      ),
    );

    final ids = [for (final view in views.created) customId(paramsOf(view))];
    expect(ids.toSet(), hasLength(2));
    expect(runtime.ui.localizationResolvers.length, 2);

    for (final id in ids) {
      await fake.deliver(_ask, _request(id));
    }

    expect(answers(), [
      {'event_id': 'hr_1', 'result': 'de'},
      {'event_id': 'hr_1', 'result': 'fr'},
    ]);

    await tester.pumpWidget(const SizedBox());
    expect(runtime.ui.localizationResolvers.length, 0);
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

const _ask = 'flow_view_did_ask_localization';
const _answer = 'flow_view_did_answer_localization';

Map<String, dynamic> _request(String resolverId) => {
  'event_id': 'hr_1',
  'resolver_id': resolverId,
  'preferred_locales': ['fr'],
  'locales': ['en', 'de', 'fr'],
  'default_locale': 'en',
};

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
