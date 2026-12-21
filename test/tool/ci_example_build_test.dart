// The example-android job of ci.yml builds the example app as a release APK on every pull request. android-unit only
// compiles the plugin: the Kotlin of the example, the merge of the manifests, the registration of the plugins, the Dart
// of the example compiled ahead of time, lintVitalRelease and R8 (which the Flutter Gradle plugin turns on for release
// builds) would otherwise break only in the build the release checklist runs by hand. A debug, config-only or
// unshrunk build, or one for a single ABI, would pass while the release build fails.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import 'workflow_limits.dart';

const _workflowPath = '.github/workflows/ci.yml';
const _job = 'example-android';

/// The flags that would make the build something other than the release APK of every ABI, shrunk by R8.
const _forbidden = ['--debug', '--profile', '--config-only', '--no-shrink', '-Pshrink=false', '--target-platform'];

/// What is wrong with [run] as the command that builds the example: it must build the release APK and must not turn
/// it into another build.
List<String> _apkBuildProblems(String run) => [
  if (!run.contains('flutter build apk --release')) 'does not run flutter build apk --release',
  for (final flag in _forbidden)
    if (run.contains(flag)) 'passes $flag',
];

YamlMap _exampleJob() =>
    ((loadYaml(File(_workflowPath).readAsStringSync()) as YamlMap)['jobs'] as YamlMap)[_job] as YamlMap;

List<YamlMap> _steps() => [for (final step in _exampleJob()['steps'] as YamlList) step as YamlMap];

void main() {
  test('example-android builds on every event on Linux, with a time limit', () {
    final job = _exampleJob();
    expect(job['runs-on'], 'ubuntu-latest');
    expect(job.containsKey('if'), isFalse);
    expect(job['timeout-minutes'], isA<int>());
  });

  test('example-android builds the example as a release APK of every ABI, shrunk by R8', () {
    final builds = _steps().where((s) => '${s['run']}'.contains('flutter build')).toList();
    expect(builds, hasLength(1));
    expect(builds.single['working-directory'], 'example');
    expect(_apkBuildProblems('${builds.single['run']}'), isEmpty);
  });

  test('the build step of example-android has a time limit within the job', () {
    final builds = _steps().where((s) => '${s['run']}'.contains('flutter build')).toList();
    expect(limitProblems(_job, builds, _exampleJob()['timeout-minutes'] as int), isEmpty);
  });

  group('a build command', () {
    test('that builds the release APK is right', () {
      expect(_apkBuildProblems('flutter pub get && flutter build apk --release'), isEmpty);
    });

    test('that builds anything else, or narrows the release build, is wrong', () {
      expect(_apkBuildProblems('flutter build apk'), ['does not run flutter build apk --release']);
      expect(_apkBuildProblems('flutter build apk --debug'), [
        'does not run flutter build apk --release',
        'passes --debug',
      ]);
      expect(_apkBuildProblems('flutter build apk --config-only'), hasLength(2));
      expect(_apkBuildProblems('flutter build apk --release --no-shrink'), ['passes --no-shrink']);
      expect(_apkBuildProblems('flutter build apk --release -Pshrink=false'), ['passes -Pshrink=false']);
      expect(_apkBuildProblems('flutter build apk --release --target-platform android-arm64'), [
        'passes --target-platform',
      ]);
    });
  });

  group('the time limits of a job', () {
    List<YamlMap> steps(String text) => [for (final s in loadYaml(text) as YamlList) s as YamlMap];

    test('fit when every build step has one and they leave the job 5 minutes', () {
      expect(limitProblems('j', steps('[{name: a, timeout-minutes: 20}]'), 25), isEmpty);
      expect(limitProblems('j', steps('[{name: a, timeout-minutes: 20}, {name: b, timeout-minutes: 5}]'), 30), isEmpty);
    });

    // A shorter limit fails a step on a runner that is only a little slow.
    test('do not fit when a build step has a limit under 5 minutes', () {
      expect(limitProblems('j', steps('[{name: a, timeout-minutes: 4}, {name: b, timeout-minutes: 20}]'), 29), [
        'j: the step a has a limit under 5 minutes (4)',
      ]);
    });

    // Minutes beyond the step limits and the spare ones are explained by no comment and let a hang run longer.
    test('do not fit when the job keeps more than the step limits and 5 minutes', () {
      expect(limitProblems('j', steps('[{name: a, timeout-minutes: 20}]'), 30), [
        'j: the job timeout (30) is more than the step limits (20) and 5 spare minutes',
      ]);
    });

    test('do not fit when a build step has none or they leave less than 5 minutes', () {
      expect(limitProblems('j', steps('[{name: a}]'), 30), ['j: the step a has no timeout-minutes']);
      expect(limitProblems('j', steps('[{name: a, timeout-minutes: 21}]'), 25), [
        'j: the step limits (21) and 5 spare minutes exceed the job timeout (25)',
      ]);
    });
  });
}
