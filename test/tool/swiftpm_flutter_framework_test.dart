// Flutter 3.41 and later generate a FlutterFramework Swift package, and a plugin's Package.swift is meant to depend on
// it. The plugin still supports Flutter 3.32, where that package does not exist and SwiftPM would fail to resolve the
// dependency, so both manifests leave it out. The comment that says so in ios/adapty_flutter/Package.swift also
// silences the warning Flutter prints when it builds the example (it looks for the word in the file), so this test
// is the reminder: it fails once the floor in pubspec.yaml reaches 3.41 and a manifest still has no dependency.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

const _manifests = ['ios/adapty_flutter/Package.swift', 'tool/kids/Package.swift'];

/// The first Flutter version that generates the FlutterFramework package.
const _frameworkSince = [3, 41, 0];

final _package = RegExp(r'\.package\(\s*name:\s*"FlutterFramework"\s*,\s*path:\s*"\.\./FlutterFramework"\s*\)');
final _product = RegExp(r'\.product\(\s*name:\s*"FlutterFramework"\s*,\s*package:\s*"FlutterFramework"\s*\)');

/// The Swift [source] without its comments: `//` to the end of the line and `/* … */` are dropped, except inside a
/// string literal, which is kept whole.
String stripSwiftComments(String source) {
  final out = StringBuffer();
  var i = 0;
  while (i < source.length) {
    if (source.startsWith('"', i)) {
      final start = i++;
      while (i < source.length && source[i] != '"' && source[i] != '\n') {
        i += source[i] == r'\' ? 2 : 1;
      }
      i = i < source.length && source[i] == '"' ? i + 1 : i;
      out.write(source.substring(start, i > source.length ? source.length : i));
    } else if (source.startsWith('//', i)) {
      final end = source.indexOf('\n', i);
      i = end < 0 ? source.length : end;
    } else if (source.startsWith('/*', i)) {
      final end = source.indexOf('*/', i + 2);
      i = end < 0 ? source.length : end + 2;
      out.write(' ');
    } else {
      out.write(source[i++]);
    }
  }
  return out.toString();
}

/// The version of the floor [constraint], such as `>=3.32.0`.
List<int> _floorOf(String constraint) {
  final match = RegExp(r'^>=\s*(\d+)\.(\d+)\.(\d+)').firstMatch(constraint.trim());
  expect(match, isNotNull, reason: 'the Flutter constraint $constraint has no floor');
  return [
    for (final i in [1, 2, 3]) int.parse(match![i]!),
  ];
}

bool _atLeast(List<int> version, List<int> other) {
  for (var i = 0; i < 3; i++) {
    if (version[i] != other[i]) return version[i] > other[i];
  }
  return true;
}

/// What is wrong with the FlutterFramework dependency of the Swift [manifest] for the Flutter floor [constraint].
List<String> _frameworkProblems(String manifest, String constraint) {
  final code = stripSwiftComments(manifest);
  if (_atLeast(_floorOf(constraint), _frameworkSince)) {
    return [
      if (!_package.hasMatch(code)) 'no .package(name: "FlutterFramework", path: "../FlutterFramework")',
      if (!_product.hasMatch(code)) 'no .product(name: "FlutterFramework", package: "FlutterFramework")',
    ];
  }
  return [if (_package.hasMatch(code)) 'a FlutterFramework dependency below Flutter 3.41, where it does not resolve'];
}

void main() {
  final constraint =
      '${((loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap)['environment'] as YamlMap)['flutter']}';

  for (final path in _manifests) {
    test('$path depends on FlutterFramework exactly when the Flutter floor generates it', () {
      expect(_frameworkProblems(File(path).readAsStringSync(), constraint), isEmpty);
    });
  }

  group('the rule', () {
    const dependency = '''
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
    ],
    targets: [.target(name: "a", dependencies: [
        .product(name: "FlutterFramework", package: "FlutterFramework"),
    ])]
''';
    const none = '''
    dependencies: [
        .package(url: "https://github.com/adaptyteam/AdaptySDK-iOS.git", exact: "4.8.0"),
    ],
''';
    const inLineComments = '''
    // Add .package(name: "FlutterFramework", path: "../FlutterFramework") and
    // .product(name: "FlutterFramework", package: "FlutterFramework") once the floor is 3.41.
    dependencies: [],
''';
    const inBlockComment = '''
    /* .package(name: "FlutterFramework", path: "../FlutterFramework"),
       .product(name: "FlutterFramework", package: "FlutterFramework") */
    dependencies: [],
''';

    test('below Flutter 3.41 takes a manifest without the dependency and refuses one with it', () {
      expect(_frameworkProblems(none, '>=3.32.0'), isEmpty);
      expect(_frameworkProblems(dependency, '>=3.32.0'), hasLength(1));
    });

    test('from Flutter 3.41 takes a manifest with the dependency and refuses one without it', () {
      for (final floor in ['>=3.41.0', '>=3.47.0']) {
        expect(_frameworkProblems(dependency, floor), isEmpty, reason: floor);
        expect(_frameworkProblems(none, floor), hasLength(2), reason: floor);
      }
    });

    test('reads a dependency that is only in a comment as no dependency', () {
      for (final manifest in [inLineComments, inBlockComment]) {
        expect(_frameworkProblems(manifest, '>=3.32.0'), isEmpty);
        expect(_frameworkProblems(manifest, '>=3.41.0'), hasLength(2));
        expect(_frameworkProblems(manifest, '>=3.47.0'), hasLength(2));
      }
    });

    test('keeps a real dependency followed by a comment', () {
      const commented = '''
        .package(name: "FlutterFramework", path: "../FlutterFramework"), // generated by Flutter
        .product(name: "FlutterFramework", package: "FlutterFramework") /* the engine */,
''';
      expect(_frameworkProblems(commented, '>=3.41.0'), isEmpty);
    });

    test('keeps // inside a string, and what follows the string on the line', () {
      const url = '''
        .package(url: "https://github.com/a/b.git", exact: "1.0.0"), .package(name: "FlutterFramework", path: "../FlutterFramework"),
        .product(name: "FlutterFramework", package: "FlutterFramework"),
''';
      expect(stripSwiftComments(url), contains('"https://github.com/a/b.git"'));
      expect(_frameworkProblems(url, '>=3.41.0'), isEmpty);
      expect(stripSwiftComments(r'let a = "x\"//y" // z'), r'let a = "x\"//y" ');
    });
  });
}
