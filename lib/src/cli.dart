import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import 'building/build_target.dart';
import 'commands/check_commands.dart';
import 'commands/git_commands.dart';
import 'commands/project_commands.dart';
import 'commands/toolkit_command.dart';
import 'core/exceptions.dart';
import 'core/logger.dart';
import 'core/process_runner.dart';
import 'core/project.dart';
import 'core/toolkit.dart';
import 'version.dart';

/// The `flutter-toolkit` command line. The parameters replace the real
/// terminal and processes in tests.
class ToolkitRunner extends CommandRunner<int> {
  ToolkitRunner({
    StringSink? out,
    StringSink? err,
    ProcessRunner? processes,
    Map<String, String>? environment,
    String? operatingSystem,
  }) : _out = out ?? stdout,
       _err = err ?? stderr,
       _processes = processes ?? SystemProcessRunner(),
       _environment = environment ?? Platform.environment,
       _operatingSystem = operatingSystem ?? Platform.operatingSystem,
       super('flutter-toolkit', 'DevOps automation for Flutter projects.') {
    argParser
      ..addFlag('version', negatable: false, help: 'Print the version.')
      ..addOption(
        'project-dir',
        abbr: 'C',
        help: 'Project folder. Defaults to the current folder.',
      )
      ..addOption('config', help: 'Path of the configuration file.')
      ..addFlag(
        'dry-run',
        abbr: 'n',
        negatable: false,
        help: 'Print commands and file changes without performing them.',
      )
      ..addFlag(
        'verbose',
        abbr: 'v',
        negatable: false,
        help: 'Print details, such as every command.',
      )
      ..addFlag(
        'quiet',
        abbr: 'q',
        negatable: false,
        help: 'Print only errors.',
      )
      ..addFlag('color', defaultsTo: true, help: 'Use colors in a terminal.')
      ..addOption('log-file', help: 'Also append all output to this file.');

    addCommand(DoctorCommand());
    addCommand(
      CommandGroup('create', 'Create a Flutter app, package or plugin.', [
        CreateCommand(ProjectType.app),
        CreateCommand(ProjectType.package),
        CreateCommand(ProjectType.plugin),
      ]),
    );
    addCommand(SetupCommand());
    addCommand(
      CommandGroup('config', 'Create or check flutter_toolkit.yaml.', [
        ConfigInitCommand(),
        ConfigValidateCommand(),
      ]),
    );
    addCommand(QualityCommand());
    addCommand(FormatCommand());
    addCommand(AnalyzeCommand());
    addCommand(DependenciesCommand());
    addCommand(TestCommand());
    addCommand(
      CommandGroup('build', 'Build the app and collect the output.', [
        for (final target in BuildTarget.values) BuildCommand(target),
        BuildCommand(null),
      ]),
    );
    addCommand(
      CommandGroup('release', 'Prepare, check and tag a release.', [
        ReleasePrepareCommand(),
        ReleaseValidateCommand(),
        ReleaseNotesCommand(),
        ReleaseTagCommand(),
      ]),
    );
    addCommand(
      CommandGroup('hooks', 'Install, remove or run Git hooks.', [
        HooksInstallCommand(),
        HooksUninstallCommand(),
        HooksRunCommand(),
      ]),
    );
    addCommand(
      CommandGroup('git', 'Check Git conventions.', [GitValidateCommand()]),
    );
    addCommand(
      CommandGroup('ci', 'Set up continuous integration.', [CiInitCommand()]),
    );
  }

  final StringSink _out;
  final StringSink _err;
  final ProcessRunner _processes;
  final Map<String, String> _environment;
  final String _operatingSystem;
  Toolkit? _toolkit;

  /// Runs [args] and returns the process exit code. Never throws.
  Future<int> execute(List<String> args) async {
    try {
      return await run(args) ?? ExitCodes.success;
    } on UsageException catch (e) {
      _err.writeln('$e');
      return ExitCodes.usage;
    } on ToolkitException catch (e) {
      final logger = _toolkit?.logger;
      logger == null
          ? _err.writeln('[error] ${e.message}')
          : logger.error(e.message);
      return e.exitCode;
    } on FileSystemException catch (e) {
      _err.writeln('[error] ${e.message}: ${e.path} (${e.osError?.message})');
      return ExitCodes.failure;
    } catch (e, stack) {
      _err
        ..writeln('[error] Unexpected problem: $e')
        ..writeln('Please report it: $_issues')
        ..writeln(stack);
      return ExitCodes.software;
    }
  }

  static const _issues =
      'https://github.com/PushparajManickam/flutter_devops_toolkit/issues';

  @override
  Future<int?> runCommand(ArgResults topLevelResults) async {
    if (topLevelResults.flag('version')) {
      _out.writeln('flutter-toolkit $packageVersion');
      return ExitCodes.success;
    }
    return super.runCommand(topLevelResults);
  }

  @override
  void printUsage() => _out.writeln(usage);

  Toolkit toolkitFor(ArgResults global) => _toolkit ??= () {
    final root = p.normalize(p.absolute(global.option('project-dir') ?? '.'));
    if (!Directory(root).existsSync()) {
      throw ToolkitException(
        'The project folder does not exist: $root',
        exitCode: ExitCodes.usage,
      );
    }
    final config = global.option('config');
    if (config != null && !File(config).existsSync()) {
      throw ToolkitException(
        'The configuration file does not exist: $config',
        exitCode: ExitCodes.config,
      );
    }
    final log = global.option('log-file');
    return Toolkit(
      root: root,
      configPath: config == null ? null : p.absolute(config),
      dryRun: global.flag('dry-run'),
      processes: _processes,
      environment: _environment,
      operatingSystem: _operatingSystem,
      logger: Logger(
        out: _out,
        err: _err,
        file: log == null ? null : File(p.absolute(log)),
        level: global.flag('quiet')
            ? LogLevel.quiet
            : global.flag('verbose')
            ? LogLevel.verbose
            : LogLevel.normal,
        color:
            global.flag('color') &&
            identical(_out, stdout) &&
            stdout.hasTerminal &&
            stdout.supportsAnsiEscapes &&
            !_environment.containsKey('NO_COLOR'),
      ),
    );
  }();
}
