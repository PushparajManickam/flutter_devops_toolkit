import 'dart:io';

import 'package:flutter_devops_toolkit/src/automation/project_creator.dart';
import 'package:flutter_devops_toolkit/src/core/exceptions.dart';
import 'package:flutter_devops_toolkit/src/core/process_runner.dart';
import 'package:flutter_devops_toolkit/src/version.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('the version constant matches pubspec.yaml', () {
    final pubspec = loadYaml(File('pubspec.yaml').readAsStringSync()) as Map;
    expect(packageVersion, pubspec['version']);
  });

  group('checkBatchArguments', () {
    const batch = r'C:\flutter\bin\flutter.bat';
    void check(String executable, String argument) =>
        SystemProcessRunner.checkBatchArguments(executable, [argument]);

    test('refuses characters that cmd.exe interprets', () {
      for (final argument in [
        'a&calc',
        '%PATH%',
        'a|b',
        'x>y',
        'a"b',
        'a\nb',
      ]) {
        expect(() => check(batch, argument), throwsA(isA<ToolkitException>()));
        expect(
          () => check(r'C:\bin\fvm.exe', argument),
          throwsA(isA<ToolkitException>()),
        );
      }
    });

    test('accepts ordinary arguments and real executables', () {
      check(batch, '--description=A (nice) app: yes');
      check(r'C:\Git\git.exe', 'a & b');
    });

    test('does not reveal the value', () {
      expect(
        () => check(batch, '--dart-define=KEY=secret&1'),
        throwsA(
          isA<ToolkitException>().having(
            (e) => e.message,
            'message',
            isNot(contains('secret')),
          ),
        ),
      );
    });
  });

  test('which finds an executable and reports a missing one', () {
    final runner = SystemProcessRunner();
    expect(runner.which('dart'), isNotNull);
    expect(runner.which('surely-not-installed'), isNull);
  });

  test('a missing program gives exit code 69', () {
    expect(
      SystemProcessRunner().run([
        'surely-not-installed',
      ], workingDirectory: '.'),
      throwsA(
        isA<ToolkitException>().having(
          (e) => e.exitCode,
          'exitCode',
          ExitCodes.unavailable,
        ),
      ),
    );
  });

  test('project names', () {
    expect(projectNameProblem('my_app2'), isNull);
    expect(projectNameProblem('MyApp'), contains('"my_app"'));
    expect(projectNameProblem('my-app'), contains('"my_app"'));
    expect(projectNameProblem('2fast'), contains('"fast"'));
    expect(projectNameProblem('class'), contains('reserved'));
    expect(projectNameProblem('../evil'), isNotNull);
    expect(projectNameProblem(''), isNotNull);
  });
}
