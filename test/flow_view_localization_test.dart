// What `AdaptyUI().createFlowView()` sends for the localization of a flow: the preferred locales as given and the
// strategy, and for a custom strategy the id of its resolver, which the runtime keeps only while the call runs.
import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:adapty_flutter/src/models/adapty_flow.dart';
import 'package:adapty_flutter/src/runtime/adapty_runtime.dart';
import 'package:flutter/painting.dart' show Color, LinearGradient;
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_transport.dart';
import 'support/test_runtime.dart';

const _method = 'adapty_ui_create_flow_view';
final _source = AdaptyUILocalizationSource(locales: ['en', 'de'], defaultLocale: 'en');

void main() {
  late FakeTransport transport;
  late AdaptyRuntime runtime;

  setUp(() {
    transport = FakeTransport()..reply(_method, _view);
    runtime = installTestRuntime(transport: transport, resolverToken: 'tok');
  });

  Map<String, dynamic> sent() => transport.calls.where((call) => call.$1 == _method).single.$2;

  test('the preferred locales are sent as given', () async {
    await AdaptyUI().createFlowView(flow: _flow(), preferredLocales: [' pt-BR', 'en']);

    expect(sent()['preferred_locales'], [' pt-BR', 'en']);
    expect(sent()['localization_strategy'], {'resolver': 'auto'});
    expect(sent(), isNot(contains('locale')));
  });

  test('an empty list is sent empty', () async {
    await AdaptyUI().createFlowView(flow: _flow(), preferredLocales: const []);

    expect(sent()['preferred_locales'], isEmpty);
    expect(sent()['localization_strategy'], {'resolver': 'auto'});
  });

  test('a built-in strategy is sent by name', () async {
    await AdaptyUI().createFlowView(
      flow: _flow(),
      preferredLocales: const ['fr'],
      localizationStrategy: AdaptyUILocalizationStrategy.system,
    );

    expect(sent()['localization_strategy'], {'resolver': 'system'});
  });

  test('a custom strategy sends its id and fallback resolver and forgets the resolver after the call', () async {
    await AdaptyUI().createFlowView(
      flow: _flow(),
      preferredLocales: const ['de'],
      localizationStrategy: AdaptyUILocalizationStrategy.custom(
        (preferred, source) => 'de',
        fallbackResolver: AdaptyUILocalizationResolver.legacy,
      ),
    );

    expect(sent()['localization_strategy'], {'resolver': 'legacy', 'custom_id': 'flutter_tok_0'});
    expect(runtime.ui.localizationResolvers.length, 0);
  });

  test('the resolver is forgotten when the call fails', () async {
    transport.replyError(_method, code: 2002);

    await expectLater(
      AdaptyUI().createFlowView(
        flow: _flow(),
        preferredLocales: const [],
        localizationStrategy: AdaptyUILocalizationStrategy.custom((preferred, source) => null),
      ),
      throwsA(isA<AdaptyError>()),
    );

    expect(sent()['localization_strategy'], {'resolver': 'auto', 'custom_id': 'flutter_tok_0'});
    expect(runtime.ui.localizationResolvers.length, 0);
  });

  test("nothing is registered when a custom asset can't be encoded", () async {
    await expectLater(
      AdaptyUI().createFlowView(
        flow: _flow(),
        preferredLocales: const [],
        localizationStrategy: AdaptyUILocalizationStrategy.custom((preferred, source) => null),
        customAssets: {
          'broken': const AdaptyCustomAsset.linearGradient(
            gradient: LinearGradient(colors: [Color(0xFF000000), Color(0xFFFFFFFF)], stops: [0.0]),
          ),
        },
      ),
      throwsA(isA<AdaptyError>().having((error) => error.code, 'code', AdaptyErrorCode.wrongParam)),
    );

    expect(runtime.ui.localizationResolvers.length, 0);
    expect(transport.calls.where((call) => call.$1 == _method), isEmpty);

    // The id is drawn only after the arguments are encoded: the next custom call still gets the first one.
    await AdaptyUI().createFlowView(
      flow: _flow(),
      preferredLocales: const [],
      localizationStrategy: AdaptyUILocalizationStrategy.custom((preferred, source) => null),
    );
    expect(sent()['localization_strategy'], {'resolver': 'auto', 'custom_id': 'flutter_tok_0'});
  });

  test('two calls in flight keep their own resolvers', () async {
    final held = transport.hold(_method);
    final resolvers = runtime.ui.localizationResolvers;

    final first = AdaptyUI().createFlowView(
      flow: _flow(),
      preferredLocales: const ['de'],
      localizationStrategy: AdaptyUILocalizationStrategy.custom((preferred, source) => 'first'),
    );
    final second = AdaptyUI().createFlowView(
      flow: _flow(),
      preferredLocales: const ['en'],
      localizationStrategy: AdaptyUILocalizationStrategy.custom((preferred, source) => 'second'),
    );
    await pumpEventQueue();

    final ids = [
      for (final (method, arguments) in transport.calls)
        if (method == _method) (arguments['localization_strategy'] as Map<String, dynamic>)['custom_id'],
    ];
    expect(ids, ['flutter_tok_0', 'flutter_tok_1']);
    expect(resolvers.length, 2);
    expect(await resolvers.resolverFor('flutter_tok_0')!(const ['de'], _source), 'first');
    expect(await resolvers.resolverFor('flutter_tok_1')!(const ['en'], _source), 'second');

    held.complete();
    await Future.wait([first, second]);

    expect(resolvers.length, 0);
  });
}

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
