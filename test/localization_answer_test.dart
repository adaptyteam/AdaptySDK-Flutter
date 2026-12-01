// How the SDK answers the native side when a flow view asks a custom localization resolver: the choice of the resolver,
// or no choice when the resolver is gone, throws or the request can't be read. Only a resolver id of this runtime is
// answered; another runtime's request is left to its owner, and the native side falls back after its timeout.
import 'dart:async';

import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:adapty_flutter/src/models/adapty_flow.dart';
import 'package:adapty_flutter/src/runtime/adapty_internal_error_sink.dart';
import 'package:adapty_flutter/src/runtime/adapty_runtime.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/capturing_log_sink.dart';
import 'support/collecting_error_sink.dart';
import 'support/fake_transport.dart';
import 'support/test_runtime.dart';

const _ask = 'flow_view_did_ask_localization';
const _answer = 'flow_view_did_answer_localization';
const _create = 'adapty_ui_create_flow_view';

Map<String, dynamic> _request({String resolverId = 'flutter_tok_0', String eventId = 'hr_1'}) => {
  'event_id': eventId,
  'resolver_id': resolverId,
  'preferred_locales': ['de-DE'],
  'locales': ['en', 'de', 'pt-BR'],
  'default_locale': 'en',
};

void main() {
  late FakeTransport fake;
  late CollectingErrorSink sink;
  late CapturingLogSink log;
  late AdaptyRuntime rt;

  setUp(() {
    fake = FakeTransport();
    sink = CollectingErrorSink();
    log = CapturingLogSink();
    rt = installTestRuntime(transport: fake, resolverToken: 'tok', errorSink: sink, logSink: log);
  });

  List<Map<String, dynamic>> answers() => [
    for (final (method, arguments) in fake.calls)
      if (method == _answer) arguments,
  ];

  List<String> lines(AdaptyLogLevel level) => [
    for (final (lineLevel, message) in log.lines)
      if (lineLevel == level) message,
  ];

  List<(AdaptyInternalErrorKind, String, String?)> records() => [
    for (final record in sink.records) (record.kind, record.context, record.correlationId),
  ];

  test("the resolver's choice is sent back", () async {
    final asked = <List<Object?>>[];
    rt.ui.localizationResolvers.register((preferred, source) {
      asked.add([preferred, source.locales, source.defaultLocale]);
      return 'de';
    });

    await fake.deliver(_ask, _request());

    expect(asked, [
      [
        ['de-DE'],
        ['en', 'de', 'pt-BR'],
        'en',
      ],
    ]);
    expect(answers(), [
      {'event_id': 'hr_1', 'result': 'de'},
    ]);
    expect(sink.records, isEmpty);
    expect(lines(AdaptyLogLevel.warn), isEmpty);
  });

  test('an async resolver is awaited', () async {
    rt.ui.localizationResolvers.register((preferred, source) async {
      await Future<void>.delayed(Duration.zero);
      return 'pt-BR';
    });

    await fake.deliver(_ask, _request());

    expect(answers(), [
      {'event_id': 'hr_1', 'result': 'pt-BR'},
    ]);
  });

  test('null is sent back without a result', () async {
    rt.ui.localizationResolvers.register((preferred, source) => null);

    await fake.deliver(_ask, _request());

    expect(answers(), [
      {'event_id': 'hr_1'},
    ]);
    expect(sink.records, isEmpty);
  });

  for (final (name, resolver) in <(String, AdaptyUICustomLocalizationResolver)>[
    ('a synchronous throw', (preferred, source) => throw StateError('boom')),
    ('a failed future', (preferred, source) => Future<String?>.error(StateError('boom'))),
  ]) {
    test('a throwing resolver is answered without a result and reported: $name', () async {
      rt.ui.localizationResolvers.register(resolver);

      await fake.deliver(_ask, _request());

      expect(answers(), [
        {'event_id': 'hr_1'},
      ]);
      expect(records(), [(AdaptyInternalErrorKind.handlerThrew, _ask, 'hr_1')]);
      expect(sink.records.single.error, isA<StateError>());
    });
  }

  test('an own id that is no longer registered is answered without a result', () async {
    final id = rt.ui.localizationResolvers.register((preferred, source) => 'de');
    rt.ui.localizationResolvers.unregister(id);

    await fake.deliver(_ask, _request(resolverId: id));
    await fake.deliver(_ask, _request(resolverId: 'flutter_tok_7'));

    expect(answers(), [
      {'event_id': 'hr_1'},
      {'event_id': 'hr_1'},
    ]);
    expect(lines(AdaptyLogLevel.warn), [
      allOf(contains('flutter_tok_0'), contains('hr_1')),
      allOf(contains('flutter_tok_7'), contains('hr_1')),
    ]);
    expect(sink.records, isEmpty);
  });

  test("another runtime's id is not answered", () async {
    final savedLogLevel = AdaptyLogger.logLevel;
    addTearDown(() => AdaptyLogger.logLevel = savedLogLevel);
    AdaptyLogger.logLevel = AdaptyLogLevel.verbose;
    var asked = 0;
    rt.ui.localizationResolvers.register((preferred, source) {
      asked++;
      return 'de';
    });

    await fake.deliver(_ask, _request(resolverId: 'flutter_other_0'));

    expect(fake.calls, isEmpty);
    expect(asked, 0);
    expect(sink.records, isEmpty);
    expect(lines(AdaptyLogLevel.warn), isEmpty);
    expect(
      lines(AdaptyLogLevel.verbose),
      contains(allOf(contains('flutter_other_0'), contains('not a resolver of this runtime; left to its owner'))),
    );
  });

  test('an id registered for a test is owned', () async {
    rt.ui.localizationResolvers.debugRegisterAs('resolver_x', (preferred, source) => 'en');

    await fake.deliver(_ask, _request(resolverId: 'resolver_x'));

    expect(answers(), [
      {'event_id': 'hr_1', 'result': 'en'},
    ]);
  });

  test("an id outside the flow's localizations is sent as chosen, with a warning", () async {
    rt.ui.localizationResolvers.register((preferred, source) => 'de-DE');

    await fake.deliver(_ask, _request());

    expect(answers(), [
      {'event_id': 'hr_1', 'result': 'de-DE'},
    ]);
    expect(lines(AdaptyLogLevel.warn), [allOf(contains('de-DE'), contains('flutter_tok_0'))]);
    expect(sink.records, isEmpty);
  });

  // The natives send `default_locale` only when it is one of `locales`; this guards the defensive branch of the
  // dispatcher for a payload they never write.
  test('the default locale counts as a localization of the flow', () async {
    rt.ui.localizationResolvers.register((preferred, source) => 'fr');

    await fake.deliver(_ask, {
      ..._request(),
      'locales': ['en', 'de'],
      'default_locale': 'fr',
    });

    expect(answers(), [
      {'event_id': 'hr_1', 'result': 'fr'},
    ]);
    expect(lines(AdaptyLogLevel.warn), isEmpty);
  });

  test('an unreadable list of an own id is answered without a result and reported', () async {
    var asked = 0;
    rt.ui.localizationResolvers.register((preferred, source) {
      asked++;
      return 'de';
    });

    await fake.deliver(_ask, {..._request(), 'locales': 'en'});

    expect(asked, 0);
    expect(answers(), [
      {'event_id': 'hr_1'},
    ]);
    expect(records(), [(AdaptyInternalErrorKind.eventDecodeFailed, _ask, 'hr_1')]);
  });

  for (final (name, broken) in <(String, Map<String, dynamic>)>[
    ('preferred_locales missing', {'preferred_locales': null}),
    (
      'a preferred locale not a string',
      {
        'preferred_locales': ['de', 1],
      },
    ),
    (
      'a locale not a string',
      {
        'locales': ['en', 2],
      },
    ),
    ('default_locale not a string', {'default_locale': 3}),
  ]) {
    test('an own id is answered without a result when the request has $name', () async {
      rt.ui.localizationResolvers.register((preferred, source) => 'de');

      await fake.deliver(_ask, {..._request(), ...broken}..removeWhere((key, value) => value == null));

      expect(answers(), [
        {'event_id': 'hr_1'},
      ]);
      expect(records(), [(AdaptyInternalErrorKind.eventDecodeFailed, _ask, 'hr_1')]);
    });
  }

  test('an unreadable list of a foreign id is reported and not answered', () async {
    await fake.deliver(_ask, {..._request(resolverId: 'flutter_other_0'), 'locales': 'en'});

    expect(fake.calls, isEmpty);
    expect(records(), [(AdaptyInternalErrorKind.eventDecodeFailed, _ask, 'hr_1')]);
  });

  for (final (name, resolverId) in <(String, Object?)>[('missing', null), ('not a string', 42)]) {
    test('a resolver id $name is reported and not answered', () async {
      rt.ui.localizationResolvers.register((preferred, source) => 'de');

      await fake.deliver(_ask, {
        ..._request()..remove('resolver_id'),
        if (resolverId != null) 'resolver_id': resolverId,
      });

      expect(fake.calls, isEmpty);
      expect(records(), [(AdaptyInternalErrorKind.eventDecodeFailed, _ask, 'hr_1')]);
    });
  }

  test('a request without an event id goes to the catch-all and is not answered', () async {
    rt.ui.localizationResolvers.register((preferred, source) => 'de');

    await fake.deliver(_ask, _request()..remove('event_id'));

    expect(fake.calls, isEmpty);
    expect(records(), [(AdaptyInternalErrorKind.eventDecodeFailed, _ask, null)]);
  });

  test('a missing default locale reaches the resolver as null', () async {
    final defaults = <String?>[];
    rt.ui.localizationResolvers.register((preferred, source) {
      defaults.add(source.defaultLocale);
      return 'de';
    });

    await fake.deliver(_ask, _request()..remove('default_locale'));

    expect(defaults, [null]);
    expect(answers(), [
      {'event_id': 'hr_1', 'result': 'de'},
    ]);
  });

  test('a failing answer is reported, not thrown', () async {
    rt.ui.localizationResolvers.register((preferred, source) => 'de');
    fake.replyError(_answer, code: 2002);

    await fake.deliver(_ask, _request());

    expect(answers(), [
      {'event_id': 'hr_1', 'result': 'de'},
    ]);
    expect(records(), [(AdaptyInternalErrorKind.replyFailed, _answer, 'hr_1')]);
    expect(sink.records.single.error, isA<AdaptyError>());
  });

  test('overlapping asks are answered each with its own event id, whatever order they finish in', () async {
    final slow = Completer<String?>();
    final first = rt.ui.localizationResolvers.register((preferred, source) => slow.future);
    final second = rt.ui.localizationResolvers.register((preferred, source) => 'b');
    expect([first, second], ['flutter_tok_0', 'flutter_tok_1']);

    final askedFirst = fake.deliver(_ask, _request(resolverId: first, eventId: 'hr_1'));
    await fake.deliver(_ask, _request(resolverId: second, eventId: 'hr_2'));

    expect(answers(), [
      {'event_id': 'hr_2', 'result': 'b'},
    ]);

    slow.complete('a');
    await askedFirst;

    expect(answers(), [
      {'event_id': 'hr_2', 'result': 'b'},
      {'event_id': 'hr_1', 'result': 'a'},
    ]);
    expect(sink.records, isEmpty);
  });

  test('two asks of the same resolver with different event ids are answered separately', () async {
    final choices = [Completer<String?>(), Completer<String?>()];
    var next = 0;
    final id = rt.ui.localizationResolvers.register((preferred, source) => choices[next++].future);

    final a = fake.deliver(_ask, _request(resolverId: id, eventId: 'hr_1'));
    final b = fake.deliver(_ask, _request(resolverId: id, eventId: 'hr_2'));
    await pumpEventQueue();
    choices[1].complete('de');
    await b;
    choices[0].complete('pt-BR');
    await a;

    expect(answers(), [
      {'event_id': 'hr_2', 'result': 'de'},
      {'event_id': 'hr_1', 'result': 'pt-BR'},
    ]);
  });

  test('a resolver whose future never completes blocks no other ask and leaves no answer or error', () async {
    final never = rt.ui.localizationResolvers.register((preferred, source) => Completer<String?>().future);
    final other = rt.ui.localizationResolvers.register((preferred, source) => 'de');

    // Not awaited: this reply would wait for ever, and the native side has its own timeout.
    unawaited(fake.deliver(_ask, _request(resolverId: never, eventId: 'hr_1')));
    await pumpEventQueue();
    await fake.deliver(_ask, _request(resolverId: other, eventId: 'hr_2'));
    await pumpEventQueue();

    expect(answers(), [
      {'event_id': 'hr_2', 'result': 'de'},
    ]);
    expect(sink.records, isEmpty);
    expect(lines(AdaptyLogLevel.warn), isEmpty);
    expect(rt.ui.localizationResolvers.length, 2);
  });

  test('keys the request does not know are ignored', () async {
    rt.ui.localizationResolvers.register((preferred, source) => 'de');

    await fake.deliver(_ask, {
      ..._request(),
      'view': {'id': 'view-1'},
      'format': 2,
    });

    expect(answers(), [
      {'event_id': 'hr_1', 'result': 'de'},
    ]);
    expect(sink.records, isEmpty);
    expect(lines(AdaptyLogLevel.warn), isEmpty);
  });

  test('a modal view asks its resolver while it is created', () async {
    fake.reply(_create, _view);
    final held = fake.hold(_create);
    final created = AdaptyUI().createFlowView(
      flow: _flow(),
      preferredLocales: const ['de-DE'],
      localizationStrategy: AdaptyUILocalizationStrategy.custom((preferred, source) => 'de'),
    );
    await pumpEventQueue();
    expect(rt.ui.localizationResolvers.length, 1);

    await fake.deliver(_ask, _request());
    held.complete();
    await created;

    expect(answers(), [
      {'event_id': 'hr_1', 'result': 'de'},
    ]);
    expect(rt.ui.localizationResolvers.length, 0);
    expect(sink.records, isEmpty);
  });

  test('a slow resolver does not hold up the view; its late answer is still sent', () async {
    fake.reply(_create, _view);
    final held = fake.hold(_create);
    final choice = Completer<String?>();
    final created = AdaptyUI().createFlowView(
      flow: _flow(),
      preferredLocales: const ['de-DE'],
      localizationStrategy: AdaptyUILocalizationStrategy.custom((preferred, source) => choice.future),
    );
    await pumpEventQueue();

    final asked = fake.deliver(_ask, _request());
    await pumpEventQueue();
    held.complete();
    final view = await created;

    expect(view.id, 'view-1');
    expect(rt.ui.localizationResolvers.length, 0);
    expect(answers(), isEmpty);

    // The native side has stopped waiting by now; the late answer still goes, and nothing fails.
    choice.complete('de');
    await asked;

    expect(answers(), [
      {'event_id': 'hr_1', 'result': 'de'},
    ]);
    expect(sink.records, isEmpty);
  });

  test('the preferred locales a resolver receives are unmodifiable, and rebuilt for each ask', () async {
    final seen = <List<String>>[];
    var first = true;
    rt.ui.localizationResolvers.register((preferred, source) {
      seen.add(preferred);
      if (first) {
        first = false;
        preferred.sort();
      }
      return 'de';
    });
    final request = _request()..['preferred_locales'] = ['pt-BR', 'de-DE'];

    await fake.deliver(_ask, request);

    expect(answers(), [
      {'event_id': 'hr_1'},
    ]);
    expect(records(), [(AdaptyInternalErrorKind.handlerThrew, _ask, 'hr_1')]);
    expect(sink.records.single.error, isA<UnsupportedError>());

    await fake.deliver(_ask, request..['event_id'] = 'hr_2');

    expect(seen.last, ['pt-BR', 'de-DE']);
    expect(() => seen.last.add('fr'), throwsUnsupportedError);
    expect(answers().last, {'event_id': 'hr_2', 'result': 'de'});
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
