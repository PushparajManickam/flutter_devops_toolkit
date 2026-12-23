import 'dart:io';

import 'package:flutter_devops_toolkit/src/version.dart';
import 'package:test/test.dart';

import '../helpers.dart';

/// Runs the real program in its own process.
void main() {
  ProcessResult run(List<String> arguments) => Process.runSync(
    Platform.resolvedExecutable,
    ['bin/flutter_toolkit.dart', ...arguments],
  );

  test('--version', () {
    final result = run(['--version']);
    expect(result.exitCode, 0);
    expect('${result.stdout}'.trim(), 'flutter-toolkit $packageVersion');
  });

  test('exit codes reach the shell', () {
    expect(run(['nonsense']).exitCode, 64);
    expect(run(['-C', project({}), 'quality']).exitCode, 78);
  });

  test('tests and coverage of a real Dart project', () {
    final root = project({
      'pubspec.yaml':
          'name: demo\nenvironment:\n  sdk: ^3.14.0\n'
          'dev_dependencies:\n  test: any\n',
      'lib/demo.dart': 'int twice(int x) => x * 2;\nint unused() => 1;\n',
      'test/demo_test.dart': '''
import 'package:demo/demo.dart';
import 'package:test/test.dart';
void main() {
  test('twice', () => expect(twice(2), 4));
  test('broken', () => expect(twice(2), 5));
}
''',
    });
    final get = Process.runSync(Platform.resolvedExecutable, [
      'pub',
      'get',
    ], workingDirectory: root);
    expect(get.exitCode, 0, reason: '${get.stderr}');
    final result = run(['-C', root, 'test', '--coverage']);
    expect(result.exitCode, 1);
    final report = read(root, '.toolkit/reports/test.json');
    expect(report, contains('"passed": 1'));
    expect(report, contains('"name": "broken"'));
    expect(report, contains('"percent": 50.0'), reason: '${result.stderr}');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
