// The width of the formatter. dart format reads it from the formatter section of the nearest analysis_options.yaml
// (following include:), so the root, example and integration_test_app each carry it, and lib/ reaches the root one
// through its include. A width under another key (the old dart_code_metrics block) is read by nothing: the
// formatter falls back to 80 and rewrites most files.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

const _packages = [
  'analysis_options.yaml',
  'example/analysis_options.yaml',
  'integration_test_app/analysis_options.yaml',
];

/// What is wrong with the options of a package root: the formatter width must be 120 and no dead width key may stay.
List<String> _optionsProblems(String path, String source) {
  final problems = <String>[];
  final yaml = loadYaml(source);
  final options = yaml is YamlMap ? yaml : YamlMap();
  final formatter = options['formatter'];
  final width = formatter is YamlMap ? formatter['page_width'] : null;
  if (width != 120) problems.add('$path: formatter.page_width is ${width is String ? "'$width'" : width}, not 120');
  if (options.containsKey('dart_code_metrics')) problems.add('$path: dart_code_metrics is still there');
  return problems;
}

void main() {
  test('the root, example and integration_test_app set the formatter width to 120', () {
    final problems = [for (final path in _packages) ..._optionsProblems(path, File(path).readAsStringSync())];
    expect(problems, isEmpty);
  });

  test('lib/ takes the formatter width of the root through its include', () {
    final options = loadYaml(File('lib/analysis_options.yaml').readAsStringSync()) as YamlMap;
    expect(options['include'], '../analysis_options.yaml');
    expect(options.containsKey('formatter'), isFalse);
  });

  group('the checker fails', () {
    test('on a width of 120 only under dart_code_metrics', () {
      expect(_optionsProblems('a.yaml', 'dart_code_metrics:\n  rules:\n  line_length: 120\n'), [
        'a.yaml: formatter.page_width is null, not 120',
        'a.yaml: dart_code_metrics is still there',
      ]);
    });

    test('on another width', () {
      expect(_optionsProblems('a.yaml', 'formatter:\n  page_width: 80\n'), [
        'a.yaml: formatter.page_width is 80, not 120',
      ]);
    });

    test('on a width that YAML reads as a string', () {
      expect(_optionsProblems('a.yaml', "formatter:\n  page_width: '120'\n"), [
        "a.yaml: formatter.page_width is '120', not 120",
      ]);
    });

    test('not on the right options', () {
      expect(
        _optionsProblems('a.yaml', 'formatter:\n  page_width: 120\n\nanalyzer:\n  exclude:\n    - build/**\n'),
        isEmpty,
      );
    });
  });
}
