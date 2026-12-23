import '../building/build_service.dart';
import '../building/build_target.dart';
import '../configuration/config.dart';
import '../core/exceptions.dart';
import '../quality/dependency_checker.dart';
import '../quality/quality_service.dart';
import '../reporting/report.dart';
import '../testing/test_service.dart';
import 'toolkit_command.dart';

class QualityCommand extends ToolkitCommand {
  QualityCommand() {
    argParser.addFlag(
      'fix',
      negatable: false,
      help: 'First apply "dart fix" and formatting. Changes source files.',
    );
  }

  @override
  String get name => 'quality';
  @override
  String get description => 'Run all configured quality checks.';

  @override
  Future<int> execute() async => publish(
    await QualityService(toolkit).run(fix: argResults!.flag('fix')),
    'quality',
  );
}

class FormatCommand extends ToolkitCommand {
  FormatCommand() {
    argParser.addFlag(
      'check',
      negatable: false,
      help: 'Only report unformatted files; exit with 1 if there are any.',
    );
  }

  @override
  String get name => 'format';
  @override
  String get description => 'Format the source files.';

  @override
  Future<int> execute() async {
    final quality = QualityService(toolkit);
    if (argResults!.flag('check')) {
      final check = await quality.checkFormat();
      return publish(Report('Format check', [check]), 'format');
    }
    await quality.format();
    return ExitCodes.success;
  }
}

class AnalyzeCommand extends ToolkitCommand {
  @override
  String get name => 'analyze';
  @override
  String get description => 'Run static analysis.';

  @override
  Future<int> execute() async => publish(
    Report('Static analysis', [await QualityService(toolkit).analyze()]),
    'analyze',
  );
}

class DependenciesCommand extends ToolkitCommand {
  DependenciesCommand() {
    argParser.addFlag(
      'outdated',
      defaultsTo: true,
      help: 'Also list newer versions. Needs network access.',
    );
  }

  @override
  String get name => 'dependencies';
  @override
  String get description => 'Check dependencies without changing them.';

  @override
  Future<int> execute() async => publish(
    Report('Dependencies: ${toolkit.project.name}', [
      checkDependencies(toolkit),
      if (argResults!.flag('outdated')) await checkOutdated(toolkit),
    ]),
    'dependencies',
  );
}

class TestCommand extends ToolkitCommand {
  TestCommand() {
    argParser.addFlag(
      'coverage',
      defaultsTo: null,
      help:
          'Measure line coverage and check coverage.minimum. '
          'Defaults to coverage.enabled.',
    );
  }

  @override
  String get name => 'test';
  @override
  String get description =>
      'Run tests: unit, widget or integration. '
      'Runs unit and widget tests by default.';
  @override
  List<String> get positionals => ['[unit|widget|integration]'];

  @override
  Future<int> execute() async {
    final kind = switch (positional(0)) {
      null => null,
      final value =>
        TestKind.values.where((k) => k.name == value).firstOrNull ??
            (usageException('Unknown kind of test: $value')),
    };
    final report = await TestService(toolkit).run(
      kind: kind,
      coverage:
          argResults!['coverage'] as bool? ?? toolkit.config.coverageEnabled,
    );
    return publish(report, 'test');
  }
}

/// `build <target>`, or `build all` when [target] is null.
class BuildCommand extends ToolkitCommand {
  BuildCommand(this.target) {
    argParser
      ..addOption(
        'mode',
        abbr: 'm',
        allowed: [for (final mode in BuildMode.values) mode.name],
        help: 'Build mode. Defaults to build.mode, which is release.',
      )
      ..addOption('flavor', help: 'Build flavor (Android, iOS and macOS).')
      ..addOption(
        'env',
        abbr: 'e',
        help: 'Environment from build.environments.',
      )
      ..addOption('target-file', abbr: 't', help: 'Entry point of the app.')
      ..addOption('build-name', help: 'Overrides the version name.')
      ..addOption('build-number', help: 'Overrides the build number.')
      ..addMultiOption(
        'dart-define',
        splitCommas: false,
        help:
            'A KEY=VALUE build constant. Not for secrets: they can be read '
            'from the built app.',
      );
    if (target == BuildTarget.ios || target == null) {
      argParser.addFlag('codesign', help: 'Sign the iOS app.');
    }
  }

  final BuildTarget? target;

  @override
  String get name => target?.id ?? 'all';
  @override
  String get description => target == null
      ? 'Build every target in build.targets.'
      : 'Build the ${target!.description}.';
  @override
  String get invocation =>
      'flutter-toolkit build $name [options] [-- <flutter build arguments>]';

  @override
  Future<int> run() {
    final rest = argResults!.rest;
    if (rest.isNotEmpty && !rest.first.startsWith('-')) {
      usageException('Unexpected argument: ${rest.first}');
    }
    return execute();
  }

  @override
  Future<int> execute() async {
    final results = argResults!;
    final targets = target == null
        ? toolkit.config.buildTargets.map(BuildTarget.byId).toList()
        : [target!];
    if (targets.isEmpty) {
      throw ToolkitException(
        'build.targets is empty in ${ToolkitConfig.fileName}.',
        exitCode: ExitCodes.config,
      );
    }
    final mode = results.option('mode');
    final options = BuildOptions(
      mode: mode == null ? null : BuildMode.values.byName(mode),
      flavor: results.option('flavor'),
      environment: results.option('env'),
      entrypoint: results.option('target-file'),
      buildName: results.option('build-name'),
      buildNumber: results.option('build-number'),
      defines: results.multiOption('dart-define'),
      codesign:
          results.options.contains('codesign') && results.flag('codesign'),
      extra: results.rest,
    );
    final service = BuildService(toolkit);
    // Reject all impossible targets before spending minutes on the first.
    for (final target in targets) {
      service.validate(target, options);
    }
    return publish(await service.run(targets, options), 'build');
  }
}
