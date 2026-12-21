// When ci.yml runs. Pull requests into release and hotfix branches, and pushes to them, happen for every release; the
// analysis, the tests, the public API check and the Android unit tests have to run there as they do on dev and master.
// On those branches pubspec.yaml and CHANGELOG.md already carry the version being released, which is not on pub.dev
// yet, so the public API check compares with the release before it, as on master.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

const _workflowPath = '.github/workflows/ci.yml';

YamlMap _workflow() => loadYaml(File(_workflowPath).readAsStringSync()) as YamlMap;

/// The `on:` section; YAML 1.1 reads a bare `on` key as true.
YamlMap _triggers() => (_workflow()['on'] ?? _workflow()[true]) as YamlMap;

/// The path filters of the push and pull request triggers: with one, a pull request that changes no matching file never
/// runs ci.yml, and a check required for merging (format) waits for it forever.
List<String> _pathFilterProblems(YamlMap triggers) => [
  for (final event in ['pull_request', 'push'])
    for (final key in ['paths', 'paths-ignore'])
      if (triggers[event] case final YamlMap on when on.containsKey(key)) '$event has $key',
];

void main() {
  test('pull requests into and pushes to dev, master, release and hotfix branches run ci.yml', () {
    for (final event in ['pull_request', 'push']) {
      final branches = (_triggers()[event] as YamlMap)['branches'] as YamlList;
      expect(branches, containsAll(['dev', 'master', 'release/**', 'hotfix/**']), reason: event);
    }
  });

  test('the public API check compares with the release before pubspec.yaml on master, release and hotfix', () {
    final env = ((_workflow()['jobs'] as YamlMap)['api'] as YamlMap)['env'] as YamlMap;
    final releaseLine = '${env['ADAPTY_RELEASE_LINE']}'.replaceAll(RegExp(r'\s+'), ' ');
    for (final condition in [
      "github.ref == 'refs/heads/master'",
      "github.base_ref == 'master'",
      "startsWith(github.ref, 'refs/heads/release/')",
      "startsWith(github.base_ref, 'release/')",
      "startsWith(github.ref, 'refs/heads/hotfix/')",
      "startsWith(github.base_ref, 'hotfix/')",
    ]) {
      expect(releaseLine, contains(condition));
    }
    expect(releaseLine, matches(RegExp(r'^\$\{\{ [^}]+ \}\}$')));
    expect(releaseLine, isNot(contains('&&')));
  });

  test('push and pull request triggers have no path filter, so a required check always gets a result', () {
    expect(_pathFilterProblems(_triggers()), isEmpty);
  });

  test('a path filter of either trigger is a problem', () {
    final triggers =
        loadYaml('''
pull_request:
  branches: [dev]
  paths: ['lib/**']
push:
  branches: [dev]
  paths-ignore: ['**.md']
''')
            as YamlMap;
    expect(_pathFilterProblems(triggers), ['pull_request has paths', 'push has paths-ignore']);
  });
}
