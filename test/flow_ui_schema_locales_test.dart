import 'package:adapty_flutter/src/models/adapty_flow.dart';
import 'package:adapty_flutter/src/models/adapty_flow_ui_schema.dart';
import 'package:flutter_test/flutter_test.dart';

/// The localizations of a flow travel in its `ui_schema`: newer native SDKs read `locales` and `default_locale` from
/// the flow the SDK sends back to load only the localization they show, so each key goes back exactly as it came.
void main() {
  test('locales and default locale go back as they came', () {
    final schema = _roundTrip({
      'locales': ['en', 'de'],
      'default_locale': 'en',
    });

    expect(schema['locales'], ['en', 'de']);
    expect(schema['default_locale'], 'en');
  });

  test('a default locale without locales goes back alone', () {
    final schema = _roundTrip({'default_locale': 'en'});

    expect(schema['default_locale'], 'en');
    expect(schema.containsKey('locales'), isFalse);
  });

  test('an empty locales list goes back empty', () {
    final schema = _roundTrip({'locales': <dynamic>[]});

    expect(schema['locales'], isEmpty);
    expect(schema.containsKey('default_locale'), isFalse);
  });

  test('a schema without them gets neither key', () {
    final schema = _roundTrip({});

    expect(schema.containsKey('locales'), isFalse);
    expect(schema.containsKey('default_locale'), isFalse);
    expect(schema.keys, unorderedEquals(['layouts', 'grids']));
  });

  test('toString names the localizations without the underscore of the private fields', () {
    final schema = AdaptyFlowUiSchemaJSONBuilder.fromJsonValue({
      'layouts': <dynamic>[],
      'grids': <dynamic>[],
      'locales': ['en', 'de'],
      'default_locale': 'en',
    });

    final text = schema.toString();

    expect(text, contains('locales: [en, de]'));
    expect(text, contains('defaultLocale: en'));
    expect(text, isNot(contains('_locales')));
    expect(text, isNot(contains('_defaultLocale')));
  });

  test('a non-string locale fails the read', () {
    expect(
      () => AdaptyFlowJSONBuilder.fromJsonValue(
        _flow({
          'locales': ['en', 1],
        }),
      ),
      throwsA(isA<TypeError>()),
    );
  });
}

/// The `ui_schema` of a flow decoded with [localization] and encoded again.
Map<String, dynamic> _roundTrip(Map<String, dynamic> localization) {
  final flow = AdaptyFlowJSONBuilder.fromJsonValue(_flow(localization));
  return (flow.jsonValue as Map<String, dynamic>)['ui_schema'] as Map<String, dynamic>;
}

Map<String, dynamic> _flow(Map<String, dynamic> localization) => {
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
  'flow_version_id': 'flow-version-id',
  'ui_schema': {
    'layouts': [
      {'flow_layout_id': 'flow-layout-id'},
    ],
    'grids': [
      {'platforms': 'all', 'devices': 'all', 'cells': <dynamic>[]},
    ],
    ...localization,
  },
  'response_created_at': 0,
};
