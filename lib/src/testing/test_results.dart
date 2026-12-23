import 'dart:convert';

import 'coverage.dart';

class TestFailure {
  TestFailure(this.name, this.file, this.error);

  final String name;
  final String file;
  final String error;
}

/// Totals from the JSON event stream of `flutter test` or `dart test`.
class TestResults {
  int passed = 0;
  int skipped = 0;
  final List<TestFailure> failures = [];

  int get total => passed + skipped + failures.length;

  /// Adds the events in [source], one JSON object per line.
  void addEvents(String source, {String root = '.'}) {
    final suites = <int, String>{};
    final tests = <int, ({String name, int suite})>{};
    final errors = <int, StringBuffer>{};
    for (final line in const LineSplitter().convert(source)) {
      if (!line.startsWith('{')) continue;
      switch (jsonDecode(line)) {
        case {
          'type': 'suite',
          'suite': {'id': final int id, 'path': final String path},
        }:
          suites[id] = projectPath(path, root);
        case {
          'type': 'testStart',
          'test': {
            'id': final int id,
            'name': final String name,
            'suiteID': final int suite,
          },
        }:
          tests[id] = (name: name, suite: suite);
        case {'type': 'error', 'testID': final int id, 'error': final error}:
          errors.putIfAbsent(id, StringBuffer.new).writeln(error);
        case {
          'type': 'testDone',
          'testID': final int id,
          'result': final String result,
          'hidden': final bool hidden,
          'skipped': final bool wasSkipped,
        }:
          if (result != 'success') {
            final test = tests[id];
            failures.add(
              TestFailure(
                test?.name ?? 'unknown test',
                suites[test?.suite] ?? 'unknown file',
                errors[id]?.toString().trim() ?? result,
              ),
            );
          } else if (wasSkipped) {
            skipped++;
          } else if (!hidden) {
            passed++;
          }
      }
    }
  }

  Map<String, Object?> toJson() => {
    'total': total,
    'passed': passed,
    'failed': failures.length,
    'skipped': skipped,
    'failures': [
      for (final f in failures)
        {'name': f.name, 'file': f.file, 'error': f.error},
    ],
  };
}
