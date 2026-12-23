import 'dart:io';

import '../configuration/config.dart';
import '../core/project.dart';
import '../core/toolkit.dart';
import '../reporting/report.dart';
import 'dependency_checker.dart';

class QualityService {
  QualityService(this.toolkit);

  final Toolkit toolkit;

  /// Runs the configured checks. With [fix], first applies `dart fix` and
  /// formatting; dependencies are never changed.
  Future<Report> run({bool fix = false}) async {
    if (fix) {
      await toolkit.execOrThrow(toolkit.dart(['fix', '--apply']));
      await format();
    }
    return Report('Quality report: ${toolkit.project.name}', [
      for (final name in toolkit.config.qualityChecks)
        await switch (name) {
          'structure' => Future.value(checkStructure()),
          'dependencies' => Future.value(checkDependencies(toolkit)),
          'format' => checkFormat(),
          'analyze' => analyze(),
          _ => checkOutdated(toolkit),
        },
    ]);
  }

  Check checkStructure() {
    final expected = {
      'pubspec.yaml',
      'analysis_options.yaml',
      'README.md',
      'lib',
      if (toolkit.project.type == ProjectType.app) 'lib/main.dart',
    };
    bool missing(String path) =>
        FileSystemEntity.typeSync(toolkit.path(path)) ==
        FileSystemEntityType.notFound;
    final required = toolkit.config.requiredPaths.where(missing);
    final recommended = [
      ...expected.where(missing),
      if (dartFiles(toolkit.root, 'test').isEmpty) 'test/*_test.dart',
    ];
    final details = [
      for (final path in required) '$path is required but missing',
      for (final path in recommended) '$path is recommended but missing',
    ];
    if (required.isNotEmpty) {
      return Check(
        'structure',
        CheckStatus.failed,
        'required files are missing',
        details,
      );
    }
    return details.isEmpty
        ? Check('structure', CheckStatus.passed, 'standard layout')
        : Check(
            'structure',
            CheckStatus.warning,
            '${details.length} suggestion(s)',
            details,
          );
  }

  /// Rewrites the project's source files with `dart format`.
  Future<void> format() => toolkit.execOrThrow(
    toolkit.dart(['format', ...toolkit.project.existingSourceDirectories]),
  );

  /// Reports unformatted files, except generated ones. [paths] limits it.
  Future<Check> checkFormat([List<String>? paths]) async {
    final targets = paths ?? toolkit.project.existingSourceDirectories;
    if (targets.isEmpty) {
      return Check('format', CheckStatus.skipped, 'no Dart files');
    }
    final output = await toolkit.exec(
      toolkit.dart(['format', '--output=none', ...targets]),
      show: false,
    );
    if (output == null) return Check('format', CheckStatus.skipped, 'dry run');
    if (!output.ok) {
      return Check('format', CheckStatus.failed, 'dart format failed', [
        output.stderr.trim(),
      ]);
    }
    final changed = [
      for (final match in RegExp(
        r'^Changed (.+\.dart)\s*$',
        multiLine: true,
      ).allMatches(output.stdout))
        if (!toolkit.config.isGenerated(match[1]!)) match[1]!,
    ];
    return changed.isEmpty
        ? Check('format', CheckStatus.passed, 'all files are formatted')
        : Check(
            'format',
            CheckStatus.failed,
            '${changed.length} file(s) need "flutter-toolkit format"',
            changed,
          );
  }

  Future<Check> analyze() async {
    final config = toolkit.config;
    final flutter = switch (config.analyzer) {
      Analyzer.auto => toolkit.project.isFlutter,
      Analyzer.dart => false,
      Analyzer.flutter || Analyzer.both => true,
    };
    final dart = !flutter || config.analyzer == Analyzer.both;
    final warnings = config.fatalWarnings
        ? '--fatal-warnings'
        : '--no-fatal-warnings';
    final commands = [
      if (flutter)
        toolkit.flutter([
          'analyze',
          config.fatalInfos ? '--fatal-infos' : '--no-fatal-infos',
          warnings,
        ]),
      if (dart)
        toolkit.dart([
          'analyze',
          if (config.fatalInfos) '--fatal-infos',
          warnings,
        ]),
    ];

    var failed = false;
    final issues = <String>{};
    for (final command in commands) {
      final output = await toolkit.exec(command, show: false);
      if (output == null) {
        return Check('analyze', CheckStatus.skipped, 'dry run');
      }
      final found = RegExp(
        r'^\s*(?:error|warning|info) [-•] .+$',
        multiLine: true,
      ).allMatches('${output.stdout}\n${output.stderr}');
      issues.addAll(found.map((m) => m[0]!.trim()));
      if (!output.ok) {
        failed = true;
        if (found.isEmpty) {
          issues.add('${output.stdout}${output.stderr}'.trim());
        }
      }
    }
    final count = issues.isEmpty ? 'no issues' : '${issues.length} issue(s)';
    return Check(
      'analyze',
      failed
          ? CheckStatus.failed
          : issues.isEmpty
          ? CheckStatus.passed
          : CheckStatus.warning,
      count,
      issues.toList(),
    );
  }
}
