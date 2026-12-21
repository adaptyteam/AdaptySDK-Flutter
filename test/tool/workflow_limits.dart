// How the build steps of a workflow job are bounded in time: each has its own `timeout-minutes`, about three times the
// longest green run and at least 5 minutes, and together with 5 minutes for the steps without a limit (setup, caches,
// checks and uploads) they make up the job's timeout. A step that hangs then fails within its own limit and names
// itself, instead of using up the whole job, and the job has no minutes that no comment explains.
import 'package:yaml/yaml.dart';

/// The minutes a job keeps beyond the limits of its build steps, for the steps that have none.
const spareMinutes = 5;

/// The shortest limit of a build step, however fast its longest green run.
const minimumStepMinutes = 5;

/// What is wrong with the time limits of the [steps] of [job], a job of [timeout] minutes: a step without
/// `timeout-minutes` or with less than [minimumStepMinutes], or limits that with [spareMinutes] do not fit in [timeout]
/// or leave it more.
List<String> limitProblems(String job, List<YamlMap> steps, int timeout) {
  final problems = <String>[];
  var sum = 0;
  for (final step in steps) {
    final limit = step['timeout-minutes'];
    if (limit is int) {
      sum += limit;
      if (limit < minimumStepMinutes) {
        problems.add(
          '$job: the step ${step['name'] ?? step['run']} has a limit under $minimumStepMinutes minutes ($limit)',
        );
      }
    } else {
      problems.add('$job: the step ${step['name'] ?? step['run']} has no timeout-minutes');
    }
  }
  if (sum + spareMinutes > timeout) {
    problems.add('$job: the step limits ($sum) and $spareMinutes spare minutes exceed the job timeout ($timeout)');
  } else if (problems.isEmpty && sum + spareMinutes < timeout) {
    problems.add(
      '$job: the job timeout ($timeout) is more than the step limits ($sum) and $spareMinutes spare minutes',
    );
  }
  return problems;
}
