// The format job of ci.yml: every tracked Dart file must be formatted at the width of analysis_options.yaml. It runs
// the Flutter of .fvmrc (ci_flutter_version_test keeps the literal), because other formatter versions format some
// files differently. The formatter takes the language version of a file from its package config, so the three
// packages are resolved before the check; and only tracked files are checked, because build/ holds copies of the
// plugin and the cases of the integration test app are generated. The job has no if:, no strategy and no concurrency
// of its own, and no step that runs a command has an if:, so every pushed commit gets a result named format (the
// check is meant to be required for merging). An if: on the checkout or on flutter-action is not caught: skipping
// either makes the check fail, not pass.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

const _job = 'format';

/// The longest the job may take: it took 30 seconds, and a few minutes more with a cold Flutter cache.
const _maxTimeout = 15;
const _action = 'subosito/flutter-action';
const _check = "git ls-files -z '*.dart' | xargs -0 dart format --output=none --set-exit-if-changed";

/// The packages to resolve: the root (null) and the two apps.
const _packages = <String?>[null, 'example', 'integration_test_app'];

/// The package a line of a run resolves in [directory], or '' when the line resolves nothing.
String? _resolved(String line, String? directory) {
  final trimmed = line.trim();
  if (trimmed == 'flutter pub get') return directory;
  final match = RegExp(r'^\(cd ([\w/.-]+) && flutter pub get\)$').firstMatch(trimmed);
  return match == null ? '' : match.group(1);
}

/// What is wrong with the format [job].
List<String> _formatJobProblems(YamlMap job) {
  final problems = <String>[];
  if (job['name'] != _job) problems.add('name is ${job['name']}, not $_job');
  if (job['runs-on'] != 'ubuntu-latest') problems.add('runs-on is ${job['runs-on']}, not ubuntu-latest');
  final timeout = job['timeout-minutes'];
  if (timeout is! int || timeout <= 0) {
    problems.add('no timeout-minutes');
  } else if (timeout > _maxTimeout) {
    problems.add('timeout-minutes is $timeout, more than $_maxTimeout');
  }
  if (job.containsKey('if')) problems.add('has an if: and could be skipped');
  if (job.containsKey('concurrency')) problems.add('has a concurrency of its own');
  if (job.containsKey('needs')) problems.add('has needs: and could be skipped');
  if (job.containsKey('continue-on-error')) problems.add('has continue-on-error and could not fail');
  if (job.containsKey('strategy')) problems.add('has a strategy: its check would not be named $_job');

  final steps = job['steps'];
  if (steps is! YamlList) return [...problems, 'no steps'];
  if (!steps.any((step) => step is YamlMap && '${step['uses']}'.startsWith('$_action@'))) {
    problems.add('no $_action step');
  }

  final resolvedAt = <String?, int>{};
  int? checkAt;
  for (final (index, step) in steps.indexed) {
    if (step is! YamlMap || step['run'] == null) continue;
    final run = '${step['run']}';
    if (run.contains('dart format')) {
      checkAt = index;
      if (run.trim() != _check) problems.add('the check runs "${run.trim()}", not "$_check"');
      if (step.containsKey('if')) problems.add('the check step has an if: and could be skipped');
      if (step.containsKey('continue-on-error'))
        problems.add('the check step has continue-on-error and could not fail');
      if (step.containsKey('working-directory'))
        problems.add('the check step has a working-directory and misses files');
      continue;
    }
    if (step.containsKey('if')) problems.add('the step ${step['name'] ?? run} has an if: and could be skipped');
    for (final line in run.split('\n')) {
      final package = _resolved(line, step['working-directory'] as String?);
      if (package != '') resolvedAt.putIfAbsent(package, () => index);
    }
  }
  if (checkAt == null) return [...problems, 'no step runs dart format'];
  for (final package in _packages) {
    if (!resolvedAt.containsKey(package)) problems.add('no step resolves ${package ?? 'the root'}');
  }
  if (resolvedAt.values.any((index) => index > checkAt!)) problems.add('a package is resolved after the check');
  return problems;
}

YamlMap _ciJob(String name) =>
    ((loadYaml(File('.github/workflows/ci.yml').readAsStringSync()) as YamlMap)['jobs'] as YamlMap)[name] as YamlMap;

/// A format job, with [timeout], [extra] job keys, the [resolve] step and the [check] command.
String _jobYaml({
  String extra = '',
  String resolve = '''
      - name: Resolve the packages
        run: |
          flutter pub get
          (cd example && flutter pub get)
          (cd integration_test_app && flutter pub get)
''',
  String check = _check,
  bool resolveFirst = true,
}) {
  final checkStep =
      '''
      - name: Check the formatting of the Dart code
        run: $check
''';
  return '''
name: format
runs-on: ubuntu-latest
timeout-minutes: 10
$extra
steps:
  - uses: actions/checkout@v5
    with:
      persist-credentials: false
  - uses: subosito/flutter-action@1a449444c387b1966244ae4d4f8c696479add0b2 # v2.23.0
    with:
      flutter-version: 3.50.1
${(resolveFirst ? resolve + checkStep : checkStep + resolve).replaceAll(RegExp('^    ', multiLine: true), '')}''';
}

List<String> _problems(String yaml) => _formatJobProblems(loadYaml(yaml) as YamlMap);

void main() {
  test('ci.yml checks the format of every tracked Dart file after resolving the three packages', () {
    expect(_formatJobProblems(_ciJob(_job)), isEmpty);
  });

  group('the checker', () {
    test('accepts the right job', () {
      expect(_problems(_jobYaml()), isEmpty);
    });

    test('fails without the pub get of integration_test_app', () {
      final resolve = '''
      - name: Resolve the packages
        run: |
          flutter pub get
          (cd example && flutter pub get)
''';
      expect(_problems(_jobYaml(resolve: resolve)), ['no step resolves integration_test_app']);
    });

    test('fails when the packages are resolved after the check', () {
      expect(_problems(_jobYaml(resolveFirst: false)), ['a package is resolved after the check']);
    });

    test('fails on dart format of the whole directory', () {
      expect(_problems(_jobYaml(check: 'dart format --output=none --set-exit-if-changed .')), [
        'the check runs "dart format --output=none --set-exit-if-changed .", not "$_check"',
      ]);
    });

    test('fails without --set-exit-if-changed', () {
      const check = "git ls-files -z '*.dart' | xargs -0 dart format --output=none";
      expect(_problems(_jobYaml(check: check)), ['the check runs "$check", not "$_check"']);
    });

    test('fails on an if:', () {
      expect(_problems(_jobYaml(extra: "if: github.event_name == 'pull_request'")), [
        'has an if: and could be skipped',
      ]);
    });

    test('fails on a concurrency of its own', () {
      expect(_problems(_jobYaml(extra: 'concurrency: format')), ['has a concurrency of its own']);
    });

    test('fails on needs:, which skips it when the job it needs fails', () {
      expect(_problems(_jobYaml(extra: 'needs: api')), ['has needs: and could be skipped']);
    });

    test('fails on continue-on-error of the job', () {
      expect(_problems(_jobYaml(extra: 'continue-on-error: true')), ['has continue-on-error and could not fail']);
    });

    test('fails on a strategy, which renames its check and leaves the required format pending', () {
      expect(_problems(_jobYaml(extra: 'strategy:\n  matrix:\n    a: [1]')), [
        'has a strategy: its check would not be named $_job',
      ]);
    });

    test('fails on a timeout above $_maxTimeout minutes', () {
      expect(_problems(_jobYaml().replaceFirst('timeout-minutes: 10', 'timeout-minutes: 360')), [
        'timeout-minutes is 360, more than $_maxTimeout',
      ]);
    });

    test('fails on an if: of a step that resolves the packages', () {
      final resolve = '''
      - name: Resolve the packages
        if: github.event_name == 'push'
        run: |
          flutter pub get
          (cd example && flutter pub get)
          (cd integration_test_app && flutter pub get)
''';
      expect(_problems(_jobYaml(resolve: resolve)), ['the step Resolve the packages has an if: and could be skipped']);
    });

    test('fails on a working-directory of the check step, which checks only the files below it', () {
      final check = '$_check\n        working-directory: example';
      expect(_problems(_jobYaml(check: check)), ['the check step has a working-directory and misses files']);
    });

    test('fails on an if: or continue-on-error of the check step', () {
      final check = '$_check\n        if: github.event_name == \'push\'';
      expect(_problems(_jobYaml(check: check)), ['the check step has an if: and could be skipped']);
      final lenient = '$_check\n        continue-on-error: true';
      expect(_problems(_jobYaml(check: lenient)), ['the check step has continue-on-error and could not fail']);
    });
  });
}
