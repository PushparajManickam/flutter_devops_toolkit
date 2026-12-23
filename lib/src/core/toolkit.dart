import 'dart:io';

import 'package:path/path.dart' as p;

import '../configuration/config.dart';
import 'exceptions.dart';
import 'logger.dart';
import 'process_runner.dart';
import 'project.dart';

/// Everything a service needs: where it runs, how it logs, what it may change.
class Toolkit {
  Toolkit({
    required this.root,
    required this.logger,
    required this.processes,
    this.dryRun = false,
    String? configPath,
    Map<String, String>? environment,
    String? operatingSystem,
  }) : configPath = configPath ?? p.join(root, ToolkitConfig.fileName),
       environment = environment ?? Platform.environment,
       operatingSystem = operatingSystem ?? Platform.operatingSystem;

  /// Absolute path of the project the command works on.
  final String root;
  final String configPath;
  final Logger logger;
  final ProcessRunner processes;
  final bool dryRun;
  final Map<String, String> environment;
  final String operatingSystem;

  late final ToolkitConfig config = ToolkitConfig.load(configPath);
  late final Project project = Project.load(root, config.projectType);

  Toolkit at(String directory) => Toolkit(
    root: directory,
    logger: logger,
    processes: processes,
    dryRun: dryRun,
    environment: environment,
    operatingSystem: operatingSystem,
  );

  String path(String relative) => p.join(root, relative);

  /// Runs [command] and streams its output. Returns null in a dry run.
  Future<ProcessOutput?> exec(
    List<String> command, {
    bool show = true,
    void Function(String line)? onLine,
  }) async {
    final text = command.map(redact).join(' ');
    if (dryRun) {
      logger.info('[dry-run] $text');
      return null;
    }
    show ? logger.info('> $text') : logger.detail('> $text');
    return processes.run(
      command,
      workingDirectory: root,
      onLine: (line) {
        show ? logger.info(line) : logger.detail(line);
        onLine?.call(line);
      },
    );
  }

  /// Like [exec], but throws when the command fails.
  Future<void> execOrThrow(List<String> command) async {
    final output = await exec(command);
    if (output != null && !output.ok) {
      throw ToolkitException(
        '"${command.map(redact).join(' ')}" failed with exit code '
        '${output.exitCode}.',
      );
    }
  }

  /// Runs a read-only command, also in a dry run.
  Future<ProcessOutput> query(List<String> command) {
    logger.detail('> ${command.join(' ')}');
    return processes.run(command, workingDirectory: root);
  }

  void write(String relative, String contents) {
    if (dryRun) {
      logger.info('[dry-run] write $relative');
      return;
    }
    File(path(relative))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(contents);
    logger.detail('wrote $relative');
  }

  /// Creates an output directory that Git ignores without touching the
  /// project's own .gitignore.
  Directory outputDirectory(String relative) {
    final top = p.join(root, p.split(p.normalize(relative)).first);
    Directory(path(relative)).createSync(recursive: true);
    final ignore = File(p.join(top, '.gitignore'));
    if (!ignore.existsSync()) ignore.writeAsStringSync('*\n');
    return Directory(path(relative));
  }

  /// Whether commands go through FVM: a pinned project uses it when installed.
  late final bool usesFvm = () {
    if (config.fvm == FvmMode.never) return false;
    final installed = processes.which('fvm') != null;
    if (config.fvm == FvmMode.always) {
      if (!installed) {
        throw ToolkitException(
          'flutter.fvm is "always" but fvm is not on PATH. '
          'See https://fvm.app for installation.',
          exitCode: ExitCodes.unavailable,
        );
      }
      return true;
    }
    return installed && pinnedVersionFile != null;
  }();

  /// The nearest `.fvmrc`, searching upwards as FVM itself does.
  late final File? pinnedVersionFile = () {
    for (var dir = Directory(root); ; dir = dir.parent) {
      for (final name in ['.fvmrc', p.join('.fvm', 'fvm_config.json')]) {
        final file = File(p.join(dir.path, name));
        if (file.existsSync()) return file;
      }
      if (dir.parent.path == dir.path) return null;
    }
  }();

  List<String> flutter(List<String> arguments) => [
    if (usesFvm) 'fvm',
    'flutter',
    ...arguments,
  ];

  List<String> dart(List<String> arguments) => [
    if (usesFvm) 'fvm',
    'dart',
    ...arguments,
  ];
}
