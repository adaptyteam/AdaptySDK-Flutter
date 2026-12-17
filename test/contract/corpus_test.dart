/// The contract corpus: how its files are read, what makes a fixture wrong for the schema and its
/// platform, and that the corpus of this repository is valid and has every case it needs.
import 'dart:convert';
import 'dart:io';

import 'package:adapty_flutter/src/constants/method.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/contract/src/contract_schema.dart';
import '../../tool/contract/src/contract_source.dart';
import '../../tool/contract/src/corpus.dart';
import '../../tool/contract/src/overlays.dart';
import '../../tool/contract/src/source_refs.dart';
import '../support/contract/temp_schema.dart';

const ios = ContractPlatform.ios;
const android = ContractPlatform.android;

/// The file of one case with the given payload.
Map<String, Object?> _case(
  Object? payload, {
  String native = 'both',
  Map<String, Object?>? expect,
  String source = 'hand',
}) => {
  'provenance': {'source': source, 'native': native},
  'expect': expect,
  'notes': 'written by hand for this test',
  'payload': payload,
};

Map<String, Object?> _violation(String keyword, String pointer) => {
  'violation': {'keyword': keyword, 'pointer': pointer},
};

/// A repository root in a fresh temporary directory with the given files under `contract/`: a map is
/// written as JSON, a string as it is.
String _repo(Map<String, Object> files) {
  final root = Directory.systemTemp.createTempSync('contract_corpus_').path;
  addTearDown(() => Directory(root).deleteSync(recursive: true));
  for (final MapEntry(key: path, value: content) in files.entries) {
    File('$root/contract/$path')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content is String ? content : jsonEncode(content));
  }
  return root;
}

/// The refs a fixture written by hand may name besides the refs of the contract record: the native it was written
/// against before a resync moved the record, which it keeps (AGENTS.md, "To resync", step 4). Each is a version tag of
/// its native, so it can be checked out, and each is named by a fixture of this repository. `android@4.4.0` is the
/// crossplatform library 4.4.0, read in AdaptySDK-Android at the tag 4.4.1, and `android@4.4.1` the crossplatform
/// library 4.4.1, read at the tag 4.4.2. The refs of 4.6 have the number of their tag.
const _earlierRefs = {'ios@4.4.1', 'ios@4.6.1', 'android@4.4.0', 'android@4.4.1', 'android@4.6.0'};

const _item = {'id': 'item-1', 'shared': true};
const _androidItem = {'id': 'item-1', 'plan': 'base'};

/// A small contract: `ping` answers true, `get` answers an item, `only_ios` is handled by iOS only,
/// `unsent` is never sent by the SDK; the event `seen` carries an item, `ios_seen` comes from iOS only.
/// An item has `shared` on iOS only and `plan` on Android only.
final ContractSchema _schema = tempSchema(
  requests: r'''
Ping.Request:
  type: object
  required: [method]
  properties:
    method: { const: "ping" }
    note: { type: string }
Ping.Response:
  type: object
  oneOf:
    - required: [error]
      properties:
        error: { $ref: "#/$defs/Error" }
    - required: [success]
      properties:
        success: { const: true }
Get.Request:
  type: object
  required: [method]
  properties:
    method: { const: "get" }
Get.Response:
  type: object
  oneOf:
    - required: [error]
      properties:
        error: { $ref: "#/$defs/Error" }
    - required: [success]
      properties:
        success: { $ref: "#/$defs/Item" }
OnlyIos.Request:
  type: object
  required: [method]
  properties:
    method: { const: "only_ios" }
OnlyIos.Response:
  type: object
  oneOf:
    - required: [success]
      properties:
        success: { const: true }
Unsent.Request:
  type: object
  required: [method]
  properties:
    method: { const: "unsent" }
Unsent.Response:
  type: object
  oneOf:
    - required: [success]
      properties:
        success: { const: true }''',
  events: r'''
Event.Seen:
  type: object
  required: [id, item]
  properties:
    id: { const: "seen" }
    item: { $ref: "#/$defs/Item" }
Event.IosSeen:
  type: object
  required: [id]
  properties:
    id: { const: "ios_seen" }''',
  defs: '''
Error:
  type: object
  required: [adapty_code, message]
  properties:
    adapty_code: { type: integer }
    message: { type: string }
Item:
  type: object
  required: [id, shared, plan]
  properties:
    id: { type: string }
    shared: { type: boolean }
    plan: { type: string }''',
  overlays: const ContractOverlays(
    platformRequired: [
      PlatformFieldRow(pointer: r'#/$defs/Item/properties/shared', platforms: {ios}, source: 'test'),
      PlatformFieldRow(pointer: r'#/$defs/Item/properties/plan', platforms: {android}, source: 'test'),
    ],
    platformMethods: [
      PlatformMethodRow(name: 'only_ios', isEvent: false, platforms: {ios}, source: 'test'),
      PlatformMethodRow(name: 'ios_seen', isEvent: true, platforms: {ios}, source: 'test'),
    ],
  ),
);

const _sent = {'ping', 'get', 'only_ios'};

/// A corpus with every case [_schema] needs, valid on every platform.
Map<String, Object> _complete() => {
  'responses/ping/default.json': _case({'success': true}),
  'responses/ping/not_true.json': _case({
    'success': false,
  }, expect: _violation('const', r'#/$requests/Ping.Response/oneOf/1/properties/success')),
  'responses/get/default.ios.json': _case({'success': _item}, native: 'ios@test'),
  'responses/get/default.android.json': _case({'success': _androidItem}, native: 'android@test'),
  'responses/get/without_id.ios.json': _case(
    {
      'success': {'shared': true},
    },
    native: 'ios@test',
    expect: _violation('required', r'#/$defs/Item'),
  ),
  'responses/only_ios/default.json': _case({'success': true}),
  'responses/only_ios/not_true.json': _case({
    'success': 1,
  }, expect: _violation('const', r'#/$requests/OnlyIos.Response/oneOf/0/properties/success')),
  'events/seen/default.ios.json': _case({'id': 'seen', 'item': _item}, native: 'ios@test'),
  'events/seen/default.android.json': _case({'id': 'seen', 'item': _androidItem}, native: 'android@test'),
  'events/seen/without_item.json': _case({'id': 'seen'}, expect: _violation('required', r'#/$events/Event.Seen')),
  'events/ios_seen/default.json': _case({'id': 'ios_seen'}),
  'events/ios_seen/wrong_id.json': _case({
    'id': 'seen',
  }, expect: _violation('const', r'#/$events/Event.IosSeen/properties/id')),
  'baseline/known_discrepancies.yaml': '[]\n',
};

List<String> _fixtureProblems(Map<String, Object> files) =>
    fixtureProblems(Corpus.load(_repo(files)), _schema, sentMethods: _sent);

List<String> _coverageProblems(Map<String, Object> files) =>
    coverageProblems(Corpus.load(_repo(files)), _schema, sentMethods: _sent);

void main() {
  group('reading the corpus', () {
    test('a case is found by kind, name, case and platform, else in the file both platforms share', () {
      final corpus = Corpus.load(_repo(_complete()));
      expect(corpus.problems, isEmpty);
      expect(
        corpus.fixture(CorpusKind.response, 'ping', 'default', android)?.path,
        'contract/responses/ping/default.json',
      );
      expect(
        corpus.fixture(CorpusKind.response, 'get', 'default', ios)?.path,
        'contract/responses/get/default.ios.json',
      );
      expect(corpus.fixture(CorpusKind.response, 'get', 'default', ios)?.platform, ios);
      expect(corpus.fixture(CorpusKind.response, 'get', 'default', android)?.payload, {'success': _androidItem});
      expect(corpus.fixture(CorpusKind.response, 'get', 'without_id', android), isNull);
      expect(corpus.fixture(CorpusKind.event, 'seen', 'default', android)?.notes, 'written by hand for this test');
      expect(corpus.fixture(CorpusKind.request, 'ping', 'default', ios), isNull);
    });

    test('a case with an expect is negative, one without is positive', () {
      final corpus = Corpus.load(_repo(_complete()));
      expect(corpus.fixture(CorpusKind.response, 'get', 'without_id', ios)?.isNegative, isTrue);
      expect(corpus.fixture(CorpusKind.response, 'get', 'default', ios)?.isNegative, isFalse);
    });

    test('a file whose name, JSON or fields do not make a case is a problem of the corpus', () {
      final corpus = Corpus.load(
        _repo({
          'responses/ping/Bad-name.json': _case({'success': true}),
          'responses/ping/broken.json': '{"provenance": ',
          'responses/ping/no_notes.json': {
            ..._case({'success': true}),
          }..remove('notes'),
          'responses/ping/extra_key.json': {
            ..._case({'success': true}),
            'payloads': 1,
          },
          'responses/ping/wrong_native.ios.json': _case({'success': true}),
          'responses/ping/wrong_source.json': _case({'success': true}, source: 'recorded'),
          'responses/ping/empty_expect.json': _case({'success': true}, expect: {}),
          'responses/ping/no_expect.json': {
            ..._case({'success': true}),
          }..remove('expect'),
          'responses/ping/default.json': _case({'success': true}),
        }),
      );
      expect(corpus.problems, hasLength(8));
      for (final name in [
        'Bad-name.json',
        'broken.json',
        'no_notes.json',
        'extra_key.json',
        'wrong_native.ios.json',
        'wrong_source.json',
        'empty_expect.json',
        'no_expect.json',
      ]) {
        expect(corpus.problems, contains(startsWith('contract/responses/ping/$name: ')));
      }
      expect(corpus.fixtures.map((f) => f.caseName), ['default']);
    });

    test('a file of one platform that names its native without a ref is a problem of the corpus', () {
      final corpus = Corpus.load(
        _repo({
          'responses/ping/default.json': _case({'success': true}),
          'responses/ping/no_ref.ios.json': _case({'success': true}, native: 'ios@'),
          'responses/ping/no_ref.android.json': _case({'success': true}, native: 'android@'),
          'responses/ping/with_ref.ios.json': _case({'success': true}, native: 'ios@1.2.3'),
        }),
      );
      expect(corpus.problems, [
        'contract/responses/ping/no_ref.android.json: provenance.native "android@" does not match a file of android',
        'contract/responses/ping/no_ref.ios.json: provenance.native "ios@" does not match a file of ios',
      ]);
      expect(corpus.fixtures.map((f) => f.path), [
        'contract/responses/ping/default.json',
        'contract/responses/ping/with_ref.ios.json',
      ]);
    });

    test('a file both platforms share that names the ref of one native is a problem of the corpus', () {
      final corpus = Corpus.load(
        _repo({
          'responses/ping/default.json': _case({'success': true}),
          'responses/ping/shared.json': _case({'success': true}, native: 'ios@1.2.3'),
        }),
      );
      expect(corpus.problems, [
        'contract/responses/ping/shared.json: provenance.native "ios@1.2.3" does not match a file of both platforms',
      ]);
      expect(corpus.fixtures.map((f) => f.path), ['contract/responses/ping/default.json']);
    });

    test('a negative response or event names the violation it breaks, and only that', () {
      final corpus = Corpus.load(
        _repo({
          'responses/ping/native_only.json': _case({'success': false}, expect: {'native': 'decodingFailed'}),
          'events/seen/both.json': _case(
            {'id': 'seen'},
            expect: {..._violation('required', r'#/$events/Event.Seen'), 'native': 'decodingFailed'},
          ),
          'requests/ping/both.json': _case(
            {'note': 1},
            expect: {..._violation('type', r'#/$requests/Ping.Request/properties/note'), 'native': 'decodingFailed'},
          ),
        }),
      );
      expect(corpus.problems, [
        'contract/responses/ping/native_only.json: expect of a response or an event is {violation: {keyword, pointer}}',
        'contract/events/seen/both.json: expect of a response or an event is {violation: {keyword, pointer}}',
      ]);
    });

    test('a directory under contract/ the corpus does not know is a problem, a file there is not', () {
      final corpus = Corpus.load(
        _repo({
          'respones/ping/default.json': _case({'success': true}),
          'notes.txt': 'kept by hand',
          'overlays/nullable.yaml': '[]\n',
          'pseudo/flow_platform_view/default.json': _case({'id': 'view-1'}),
        }),
      );
      expect(corpus.problems, ['contract/respones: not a directory of the contract']);
    });

    test('a file or a directory whose name starts with a dot is left alone', () {
      final corpus = Corpus.load(
        _repo({
          '.DS_Store': 'finder',
          'responses/.DS_Store': 'finder',
          'responses/ping/.DS_Store': 'finder',
          'responses/ping/default.json': _case({'success': true}),
        }),
      );
      expect(corpus.problems, isEmpty);
      expect(corpus.fixtures.single.path, 'contract/responses/ping/default.json');
    });

    test('values from recorded RN samples and golden files are accepted sources', () {
      final corpus = Corpus.load(
        _repo({
          'responses/ping/default.json': _case({'success': true}, source: 'rn-sample@v4.3.10'),
          'responses/ping/golden.json': _case({'success': true}, source: 'golden'),
        }),
      );
      expect(corpus.problems, isEmpty);
    });

    test('a case with a file both platforms share and a file of one platform is a problem', () {
      final corpus = Corpus.load(
        _repo({
          'responses/ping/default.json': _case({'success': true}),
          'responses/ping/default.ios.json': _case({'success': true}, native: 'ios@test'),
        }),
      );
      expect(corpus.problems, [
        'contract/responses/ping/default.ios.json: the case "default" also has a file both platforms share',
      ]);
    });

    test('the baseline is read as entries with an id, a reason and a known decision', () {
      final corpus = Corpus.load(
        _repo({
          'baseline/known_discrepancies.yaml': '''
- id: extra-key
  direction: dart_sends_extra
  decision: accepted
  reason: both natives ignore it
''',
        }),
      );
      expect(corpus.problems, isEmpty);
      expect(corpus.baseline.single.id, 'extra-key');
      expect(corpus.baseline.single.decision, 'accepted');
      expect(corpus.baseline.single.fields['direction'], 'dart_sends_extra');
      expect(Corpus.load(_repo({'baseline/known_discrepancies.yaml': '[]\n'})).baseline, isEmpty);
    });

    test('a baseline entry without a decision it knows is a problem of the corpus', () {
      final corpus = Corpus.load(
        _repo({
          'baseline/known_discrepancies.yaml': '''
- id: extra-key
  decision: ignore
  reason: both natives ignore it
''',
        }),
      );
      expect(corpus.problems, [
        'contract/baseline/known_discrepancies.yaml entry 1: decision "ignore" is not fix_dart, ask_native or accepted',
      ]);
    });
  });

  group('checking the fixtures', () {
    test('a corpus with every case, each valid on its platform, has no problems', () {
      expect(_fixtureProblems(_complete()), isEmpty);
      expect(_coverageProblems(_complete()), isEmpty);
    });

    test('a fixture of a method or an event the contract does not have is a problem', () {
      expect(
        _fixtureProblems({
          ..._complete(),
          'responses/pong/default.json': _case({'success': true}),
          'events/unseen/default.json': _case({'id': 'unseen'}),
        }),
        [
          'contract/events/unseen/default.json: the contract has no event unseen',
          'contract/responses/pong/default.json: the contract has no method pong',
        ],
      );
    });

    test('a fixture of a platform that does not handle the method or send the event is a problem', () {
      expect(
        _fixtureProblems({
          ..._complete(),
          'responses/only_ios/other.android.json': _case({'success': true}, native: 'android@test'),
          'events/ios_seen/other.android.json': _case({'id': 'ios_seen'}, native: 'android@test'),
        }),
        [
          'contract/events/ios_seen/other.android.json: android does not send ios_seen',
          'contract/responses/only_ios/other.android.json: android does not handle only_ios',
        ],
      );
    });

    test('a response of a method the SDK does not send is a problem', () {
      expect(
        _fixtureProblems({
          ..._complete(),
          'responses/unsent/default.json': _case({'success': true}),
        }),
        ['contract/responses/unsent/default.json: the SDK does not send unsent'],
      );
    });

    test('a positive fixture both platforms share must be valid on each', () {
      final files = _complete()
        ..remove('responses/get/default.ios.json')
        ..remove('responses/get/default.android.json')
        ..['responses/get/default.json'] = _case({
          'success': {'id': 'item-1', 'shared': true, 'plan': 'base'},
        });
      final problems = _fixtureProblems(files);
      expect(problems, hasLength(2));
      expect(problems[0], startsWith('contract/responses/get/default.json: not what ios sends: '));
      expect(problems[0], contains('/success/plan: platform_field at #/\$defs/Item/properties/plan'));
      expect(
        'platform_field'.allMatches(problems[0]),
        hasLength(1),
        reason: 'a matched envelope is not expanded again',
      );
      expect(problems[1], startsWith('contract/responses/get/default.json: not what android sends: '));
      expect(problems[1], contains('/success/shared: platform_field at #/\$defs/Item/properties/shared'));
    });

    test('a positive fixture without a field its platform requires is not valid', () {
      final problems = _fixtureProblems({
        ..._complete(),
        'responses/get/default.android.json': _case({
          'success': {'id': 'item-1'},
        }, native: 'android@test'),
      });
      expect(problems.single, startsWith('contract/responses/get/default.android.json: not valid on android: '));
      expect(problems.single, contains('/success: required at #/\$defs/Item (missing "plan")'));
    });

    test('a positive fixture with a key the schema lacks is not what a native sends', () {
      final problems = _fixtureProblems({
        ..._complete(),
        'events/seen/default.ios.json': _case({
          'id': 'seen',
          'item': {..._item, 'shraed': true},
        }, native: 'ios@test'),
      });
      expect(problems.single, startsWith('contract/events/seen/default.ios.json: not what ios sends: '));
      expect(problems.single, contains('/item/shraed: additionalProperties at #/\$events/Event.Seen/properties/item'));
    });

    test('a request fixture is checked in the closed request world', () {
      expect(
        _fixtureProblems({
          ..._complete(),
          'requests/ping/default.json': _case({'note': 'n'}),
        }),
        isEmpty,
      );
      final problems = _fixtureProblems({
        ..._complete(),
        'requests/ping/default.json': _case({'note': 'n', 'nite': 'typo'}),
      });
      expect(problems, hasLength(2));
      expect(problems[0], startsWith('contract/requests/ping/default.json: not valid on ios: '));
      expect(problems[0], contains('/nite: additionalProperties at #/\$requests/Ping.Request'));
    });

    test('a violation of a request fixture is allowed only when the baseline takes it away on that platform', () {
      // As the contract native does in a call declared as a case: only an item of the case of the fixture takes it.
      String baseline(String path, String platform, {String caseName = 'ping/default'}) =>
          '- id: note-typo\n  direction: request\n  entry: Ping.Request\n  path: $path\n'
          '  keyword: additionalProperties\n  platform: $platform\n  case: $caseName\n  reason: r\n  decision: accepted\n';
      Map<String, Object> files(String baselineText) => {
        ..._complete(),
        'requests/ping/default.ios.json': _case({'note': 'n', 'nite': 'typo'}, native: 'ios@test'),
        'baseline/known_discrepancies.yaml': baselineText,
      };

      expect(_fixtureProblems(files(baseline('/nite', 'ios'))), isEmpty);
      for (final other in [
        baseline('/nite', 'android'),
        baseline('/note', 'ios'),
        baseline('/nite', 'ios', caseName: 'ping/other'),
      ]) {
        expect(_fixtureProblems(files(other)), [
          allOf(startsWith('contract/requests/ping/default.ios.json: not valid on ios: '), contains('/nite')),
        ]);
      }
    });

    test('a violation of a request fixture is taken away by an entry that is not accepted only in its own case', () {
      String baseline(String caseName) =>
          '- id: note-typo\n  direction: request\n  entry: Ping.Request\n  path: /nite\n'
          '  keyword: additionalProperties\n  platform: ios\n  case: $caseName\n  reason: r\n  decision: ask_native\n';
      Map<String, Object> files(String baselineText) => {
        ..._complete(),
        'requests/ping/default.ios.json': _case({'note': 'n', 'nite': 'typo'}, native: 'ios@test'),
        'baseline/known_discrepancies.yaml': baselineText,
      };

      expect(_fixtureProblems(files(baseline('ping/default'))), isEmpty);
      expect(_fixtureProblems(files(baseline('ping/other'))), [
        allOf(startsWith('contract/requests/ping/default.ios.json: not valid on ios: '), contains('/nite')),
      ]);
    });

    test('a negative fixture must be invalid on each of its platforms', () {
      final problems = _fixtureProblems({
        ..._complete(),
        'responses/ping/still_true.json': _case({
          'success': true,
        }, expect: _violation('const', r'#/$requests/Ping.Response/oneOf/1/properties/success')),
      });
      expect(problems, [
        'contract/responses/ping/still_true.json: a negative case, but valid on ios',
        'contract/responses/ping/still_true.json: a negative case, but valid on android',
      ]);
    });

    test('a negative fixture must break what its expect names', () {
      final problems = _fixtureProblems({
        ..._complete(),
        'responses/get/without_id.ios.json': _case(
          {
            'success': {'shared': true},
          },
          native: 'ios@test',
          expect: _violation('type', r'#/$defs/Item/properties/id'),
        ),
      });
      expect(
        problems.single,
        startsWith(
          'contract/responses/get/without_id.ios.json: a negative case without type at #/\$defs/Item/properties/id on ios: ',
        ),
      );
    });

    test('a broken value is read against the branches of an anyOf envelope too', () {
      final schema = tempSchema(
        requests: r'''
Get.Request:
  type: object
  required: [method]
  properties:
    method: { const: "get" }
Get.Response:
  type: object
  anyOf:
    - required: [error]
      properties:
        error: { type: string }
    - required: [success]
      properties:
        success: { type: integer }''',
      );
      final corpus = Corpus.load(
        _repo({
          'responses/get/not_an_integer.json': _case({
            'success': 'x',
          }, expect: _violation('type', r'#/$requests/Get.Response/anyOf/1/properties/success')),
        }),
      );
      expect(fixtureProblems(corpus, schema, sentMethods: {'get'}), isEmpty);
    });

    group('a broken value under an envelope key with a slash or a tilde is read against its branch', () {
      List<String> problems(String key) {
        final schema = tempSchema(
          requests:
              '''
Get.Request:
  type: object
  required: [method]
  properties:
    method: { const: "get" }
Get.Response:
  type: object
  oneOf:
    - required: [error]
      properties:
        error: { type: string }
    - required: ["$key"]
      properties:
        "$key": { type: integer }''',
        );
        final corpus = Corpus.load(
          _repo({
            'responses/get/default.ios.json': _case({key: 'x'}, native: 'ios@test'),
          }),
        );
        return fixtureProblems(corpus, schema, sentMethods: {'get'});
      }

      for (final (key, escaped) in [('a/b', 'a~1b'), ('a~b', 'a~0b')]) {
        test('$key is $escaped in the path of the payload and in the pointer of the schema', () {
          expect(
            problems(key).single,
            allOf(
              startsWith('contract/responses/get/default.ios.json: not valid on ios: '),
              contains('/$escaped: type at #/\$requests/Get.Response/oneOf/1/properties/$escaped'),
            ),
          );
        });
      }
    });

    test('a negative request fixture that names only what the native answers has to be invalid', () {
      expect(
        _fixtureProblems({
          ..._complete(),
          'requests/ping/declined.json': _case({'note': 1}, expect: {'native': 'decodingFailed'}),
        }),
        isEmpty,
      );
      expect(
        _fixtureProblems({
          ..._complete(),
          'requests/ping/declined.json': _case({'note': 'n'}, expect: {'native': 'decodingFailed'}),
        }),
        [
          'contract/requests/ping/declined.json: a negative case, but valid on ios',
          'contract/requests/ping/declined.json: a negative case, but valid on android',
        ],
      );
    });
  });

  group('checking the coverage', () {
    test('every response and event lacking a positive default per platform or a negative case is listed', () {
      final files = _complete()
        ..remove('responses/get/default.android.json')
        ..remove('responses/only_ios/not_true.json')
        ..remove('events/seen/default.ios.json')
        ..remove('events/ios_seen/default.json');
      expect(_coverageProblems(files), [
        'contract/responses/get: no positive default for android',
        'contract/responses/only_ios: no negative case',
        'contract/events/seen: no positive default for ios',
        'contract/events/ios_seen: no positive default for ios',
      ]);
    });

    test('a positive case under another name does not count as the default', () {
      final files = _complete()
        ..remove('responses/get/default.android.json')
        ..['responses/get/other.android.json'] = _case({'success': _androidItem}, native: 'android@test');
      expect(_coverageProblems(files), ['contract/responses/get: no positive default for android']);
    });

    test('a negative default does not count as the positive one', () {
      final files = _complete()
        ..['responses/ping/default.json'] = _case({
          'success': 2,
        }, expect: _violation('const', r'#/$requests/Ping.Response/oneOf/1/properties/success'));
      expect(_coverageProblems(files), [
        'contract/responses/ping: no positive default for ios',
        'contract/responses/ping: no positive default for android',
      ]);
    });
  });

  group('the corpus of this repository', () {
    late final schema = ContractSchema.load('.');
    late final corpus = Corpus.load('.');
    final sent = {
      for (final m in NativeMethod.values) m.wireName,
      for (final r in NativeEventResponse.values) r.wireName,
    };

    test('every fixture reads, belongs to a method or an event its platform has, and is valid there', () {
      expect(fixtureProblems(corpus, schema, sentMethods: sent), isEmpty);
    });

    test('every response the SDK gets and every event has a positive default per platform and a negative case', () {
      expect(coverageProblems(corpus, schema, sentMethods: sent), isEmpty);
    });

    // A ref of a branch, such as a release branch the native deletes after the release, or one the record never had,
    // could not be checked out to read the native code a fixture follows. A fixture both platforms share names its
    // natives only in its notes, so the refs in the notes of every fixture are held the same way.
    test('every fixture names its native, in its provenance and its notes, at the ref of the record or at an earlier '
        'version tag', () {
      final refs = NativeRefs.of(ContractSource.load('.'));
      final named = <String>{};
      final wrong = <String>[];
      for (final f in [...corpus.fixtures, ...PlatformViewCases.load('.').cases]) {
        final native = f.provenance['native'] as String;
        final platform = f.platform;
        if (platform != null) {
          named.add(native);
          if (native != refs.of(platform) && !_earlierRefs.contains(native)) {
            wrong.add(
              '${f.path}: $native is neither ${refs.of(platform)}, the ref of ${ContractSource.recordPath}, nor an '
              'earlier version tag of _earlierRefs',
            );
          }
        }
        for (final ref in foreignRefs(f.notes, refs)) {
          named.add(ref);
          if (!_earlierRefs.contains(ref)) {
            wrong.add(
              '${f.path}: its notes name $ref, which is neither ${refs.ios} nor ${refs.android}, the refs of '
              '${ContractSource.recordPath}, nor an earlier version tag of _earlierRefs',
            );
          }
        }
      }
      expect(wrong, isEmpty);
      expect(_earlierRefs.where((ref) => !named.contains(ref)), isEmpty, reason: 'no fixture names these refs');
      expect(_earlierRefs.where((ref) => !RegExp(r'^(ios|android)@\d+\.\d+\.\d+$').hasMatch(ref)), isEmpty);
    });

    test('the baseline of known discrepancies reads', () {
      expect(corpus.problems, isEmpty);
      expect(File('contract/baseline/known_discrepancies.yaml').existsSync(), isTrue);
    });

    test('asking for the matched schema nodes changes no violation of any fixture', () {
      var visited = 0;
      for (final f in corpus.fixtures) {
        final entry = switch (f.kind) {
          CorpusKind.request => schema.requestEntry(f.name),
          CorpusKind.response => schema.responseEntry(f.name),
          CorpusKind.event => schema.eventEntry(f.name),
        };
        for (final platform in f.platform == null ? ContractPlatform.values : [f.platform!]) {
          for (final mode in ValidationMode.values) {
            final read = SchemaEntry(
              schema: schema,
              name: entry.name,
              pointer: entry.pointer,
              mode: mode,
              method: entry.method,
            );
            final plain = schema.validate(read, f.payload, platform: platform).violations;
            final watched = schema
                .validate(read, f.payload, platform: platform, onVisit: (_, _, {value}) => visited++)
                .violations;
            expect('${watched.join('\n')}', '${plain.join('\n')}', reason: '${f.path} ${platform.name} ${mode.label}');
          }
        }
      }
      expect(visited, greaterThan(corpus.fixtures.length));
    });
  });
}
