import 'dart:io';

import '../core/exceptions.dart';
import '../core/project.dart';
import '../core/toolkit.dart';
import '../reporting/report.dart';
import 'coverage.dart';
import 'test_results.dart';

enum TestKind { unit, widget, integration }

class TestService {
  TestService(this.toolkit);

  static const _events = '.toolkit/reports/test-events.json';
  static const _lcov = 'coverage/lcov.info';

  final Toolkit toolkit;

  /// Runs tests of [kind], or unit and widget tests together when null.
  /// Integration tests join in when the configuration enables them.
  Future<Report> run({TestKind? kind, bool coverage = false}) async {
    final config = toolkit.config;
    final results = TestResults();
    final checks = <Check>[];

    if (kind != TestKind.integration) {
      final paths = _pathsFor(kind);
      checks.add(
        paths.isEmpty
            ? Check(
                kind?.name ?? 'tests',
                CheckStatus.failed,
                'no ${kind == null ? '' : '${kind.name} '}tests found in test/',
              )
            : await _execute(kind?.name ?? 'tests', paths, coverage, results),
      );
    }
    if (kind == TestKind.integration ||
        (kind == null && config.testIntegration)) {
      final directory = config.integrationDirectory;
      checks.add(
        dartFiles(toolkit.root, directory).any(_isTest)
            ? await _execute('integration', [directory], false, results)
            : Check(
                'integration',
                CheckStatus.failed,
                'no tests found in $directory/',
              ),
      );
    }

    Coverage? measured;
    if (coverage && !toolkit.dryRun && kind != TestKind.integration) {
      final file = File(toolkit.path(_lcov));
      if (file.existsSync()) {
        measured = Coverage.parse(
          file.readAsStringSync(),
          root: toolkit.root,
          excludedSuffixes: [
            ...config.generatedSuffixes,
            ...config.coverageExclude,
          ],
        );
        final percent = measured.percent.toStringAsFixed(1);
        final enough = measured.percent >= config.coverageMinimum;
        checks.add(
          Check(
            'coverage',
            enough ? CheckStatus.passed : CheckStatus.failed,
            '$percent% of lines (${measured.hit}/${measured.found}), '
                'minimum ${config.coverageMinimum}%; details in $_lcov',
          ),
        );
      } else {
        checks.add(
          Check('coverage', CheckStatus.failed, '$_lcov was not created'),
        );
      }
    }
    return Report(
      'Test report: ${toolkit.project.name}',
      checks,
      data: {
        'tests': results.toJson(),
        if (measured != null) 'coverage': measured.toJson(),
      },
    );
  }

  Future<Check> _execute(
    String name,
    List<String> paths,
    bool coverage,
    TestResults totals,
  ) async {
    final events = File(toolkit.path(_events));
    if (!toolkit.dryRun) {
      toolkit.outputDirectory('.toolkit/reports');
      // A stale file must never be read as the result of this run.
      if (events.existsSync()) events.deleteSync();
      final lcov = File(toolkit.path(_lcov));
      if (coverage && lcov.existsSync()) lcov.deleteSync();
    }
    final flutter = toolkit.project.isFlutter;
    final arguments = [
      'test',
      '--file-reporter=json:$_events',
      if (coverage) flutter ? '--coverage' : '--coverage-path=$_lcov',
      if (name == 'integration' && toolkit.config.testDevice != null)
        '--device-id=${toolkit.config.testDevice}',
      ...paths,
    ];
    final output = await toolkit.exec(
      flutter ? toolkit.flutter(arguments) : toolkit.dart(arguments),
    );
    if (output == null) return Check(name, CheckStatus.skipped, 'dry run');

    final results = TestResults();
    if (events.existsSync()) {
      final source = events.readAsStringSync();
      results.addEvents(source, root: toolkit.root);
      totals.addEvents(source, root: toolkit.root);
    }
    final summary =
        '${results.passed} passed, ${results.failures.length} failed, '
        '${results.skipped} skipped';
    final details = [
      for (final f in results.failures) '${f.name} (${f.file})\n${f.error}',
    ];
    if (output.ok && results.failures.isEmpty && results.total > 0) {
      return Check(name, CheckStatus.passed, summary);
    }
    return Check(
      name,
      CheckStatus.failed,
      '$summary (exit code ${output.exitCode})',
      details,
    );
  }

  List<String> _pathsFor(TestKind? kind) {
    final all = dartFiles(toolkit.root, 'test').where(_isTest).toList();
    if (kind == null) return all.isEmpty ? [] : ['test'];
    final selected = {
      for (final path in all)
        if (kindOf(path, File(toolkit.path(path)).readAsStringSync()) == kind)
          path,
    };
    final paths = collapse(all, selected);
    // cmd.exe limits a command to 8191 characters, and flutter is a .bat file.
    if (paths.join(' ').length > 7000) {
      throw ToolkitException(
        'Too many mixed test files for one command. Move ${kind.name} tests '
        'into test/${kind.name}/.',
      );
    }
    return paths;
  }

  static bool _isTest(String path) => path.endsWith('_test.dart');

  /// `test/unit` and `test/widget` decide first, then the use of
  /// `testWidgets`.
  static TestKind kindOf(String path, String source) {
    if (path.startsWith('test/unit/')) return TestKind.unit;
    if (path.startsWith('test/widget/')) return TestKind.widget;
    return RegExp(r'\btest(Widgets|Goldens)\s*\(').hasMatch(source)
        ? TestKind.widget
        : TestKind.unit;
  }

  /// Replaces files by their directory where every test in it is selected.
  static List<String> collapse(
    List<String> all,
    Set<String> selected, [
    String directory = 'test',
  ]) {
    final inside = all.where((f) => f.startsWith('$directory/')).toList();
    if (!inside.any(selected.contains)) return [];
    if (inside.every(selected.contains)) return [directory];
    final children = {
      for (final f in inside)
        '$directory/${f.substring(directory.length + 1).split('/').first}',
    };
    return [
      for (final child in children)
        if (child.endsWith('.dart'))
          ...selected.contains(child) ? [child] : <String>[]
        else
          ...collapse(all, selected, child),
    ];
  }
}
