// How runs of ci.yml and l2a.yml replace each other. A new push to a pull request makes its earlier run worthless, so
// that run is cancelled. A push to dev, master, release or hotfix is never cancelled: GitHub also cancels a run that
// waits in the same group whenever a newer one queues, so a group keyed on the branch alone would drop the run of an
// earlier push to a release branch, or a manual run queued behind the nightly one. Every run that is not a pull request
// therefore gets a group of its own, keyed on the run.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

String _groupOf(String prefix) => "$prefix-\${{ github.event_name == 'pull_request' && github.ref || github.run_id }}";
final _group = _groupOf('ci');
const _cancel = r"${{ github.event_name == 'pull_request' }}";

/// What is wrong with the `concurrency` section of a workflow whose groups start with [prefix].
List<String> _concurrencyProblems(Object? concurrency, {String prefix = 'ci'}) {
  if (concurrency is! YamlMap) return ['no concurrency group'];
  final group = _groupOf(prefix);
  return [
    if (concurrency['group'] != group) 'the group is ${concurrency['group']}, not $group',
    if (concurrency['cancel-in-progress'] != _cancel)
      'cancel-in-progress is ${concurrency['cancel-in-progress']}, not $_cancel',
  ];
}

void main() {
  test('a push to a pull request cancels its earlier run of ci.yml, and a push to a branch never does', () {
    final workflow = loadYaml(File('.github/workflows/ci.yml').readAsStringSync()) as YamlMap;
    expect(_concurrencyProblems(workflow['concurrency']), isEmpty);
  });

  test('a push to a pull request cancels its earlier run of l2a.yml, and no other run is cancelled or dropped', () {
    final workflow = loadYaml(File('.github/workflows/l2a.yml').readAsStringSync()) as YamlMap;
    expect(_concurrencyProblems(workflow['concurrency'], prefix: 'l2a'), isEmpty);
  });

  group('a concurrency section', () {
    Object? section(String text) => (loadYaml(text) as YamlMap)['concurrency'];

    test(
      'that groups pull requests by their ref and pushes by their run, and cancels only on pull requests, is right',
      () {
        expect(
          _concurrencyProblems(section('concurrency:\n  group: "$_group"\n  cancel-in-progress: "$_cancel"\n')),
          isEmpty,
        );
      },
    );

    test('that is missing, groups every run by its ref, or always cancels, is wrong', () {
      expect(_concurrencyProblems(section('other: 1\n')), ['no concurrency group']);
      expect(
        _concurrencyProblems(
          section('concurrency:\n  group: "ci-\${{ github.ref }}"\n  cancel-in-progress: "$_cancel"\n'),
        ),
        hasLength(1),
      );
      expect(_concurrencyProblems(section('concurrency:\n  group: "$_group"\n  cancel-in-progress: true\n')), [
        'cancel-in-progress is true, not $_cancel',
      ]);
    });
  });
}
