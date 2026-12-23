import 'dart:io';

import 'package:path/path.dart' as p;

import '../automation/ci_service.dart';
import '../automation/project_creator.dart';
import '../automation/templates.dart';
import '../configuration/config.dart';
import '../core/doctor.dart';
import '../core/exceptions.dart';
import '../core/project.dart';
import 'toolkit_command.dart';

class DoctorCommand extends ToolkitCommand {
  @override
  String get name => 'doctor';
  @override
  String get description => 'Check the installed tools and the configuration.';

  @override
  Future<int> execute() async {
    // Only printed: doctor also runs in folders that are not projects.
    final report = await runDoctor(toolkit)
      ..print(toolkit.logger);
    return report.passed ? ExitCodes.success : ExitCodes.failure;
  }
}

class CreateCommand extends ToolkitCommand {
  CreateCommand(this.type) {
    argParser
      ..addOption(
        'destination',
        abbr: 'd',
        help: 'Folder to create the project in. Defaults to ./<name>.',
      )
      ..addOption(
        'org',
        help: 'Organization in reverse domain notation.',
        defaultsTo: 'com.example',
      )
      ..addOption('description', help: 'Description for pubspec.yaml.')
      ..addOption(
        'flutter-version',
        help: 'Create with this Flutter version and pin it. Needs FVM.',
      )
      ..addFlag('git', defaultsTo: true, help: 'Initialize a Git repository.')
      ..addFlag('pub', defaultsTo: true, help: 'Install the dependencies.')
      ..addFlag('doctor', help: 'Run "flutter doctor" at the end.');
    if (type != ProjectType.package) {
      argParser.addMultiOption(
        'platforms',
        allowed: ['android', 'ios', 'web', 'windows', 'macos', 'linux'],
        help: 'Platforms to support. Defaults to those of "flutter create".',
      );
    }
  }

  final ProjectType type;

  @override
  String get name => type.name;
  @override
  String get description => switch (type) {
    ProjectType.app => 'Create a Flutter application.',
    ProjectType.package => 'Create a reusable Flutter package.',
    _ => 'Create a Flutter plugin.',
  };
  @override
  List<String> get positionals => ['<name>'];

  @override
  Future<int> execute() async {
    final projectName = positional(0);
    if (projectName == null) usageException('Missing the project name.');
    final results = argResults!;
    final target = p.normalize(
      p.join(toolkit.root, results.option('destination') ?? projectName),
    );
    await ProjectCreator(toolkit).create(
      CreateOptions(
        name: projectName,
        type: type,
        organization: results.option('org')!,
        platforms: type == ProjectType.package
            ? []
            : results.multiOption('platforms'),
        description: results.option('description'),
        flutterVersion: results.option('flutter-version'),
        git: results.flag('git'),
        pub: results.flag('pub'),
        doctor: results.flag('doctor'),
      ),
      target,
    );
    return ExitCodes.success;
  }
}

class SetupCommand extends ToolkitCommand {
  SetupCommand() {
    argParser
      ..addFlag('git', defaultsTo: true, help: 'Initialize Git when missing.')
      ..addFlag('pub', defaultsTo: true, help: 'Install the dependencies.')
      ..addFlag('doctor', defaultsTo: true, help: 'Run "flutter doctor".');
  }

  @override
  String get name => 'setup';
  @override
  String get description =>
      'Prepare an existing project. Adds missing files and replaces none.';

  @override
  Future<int> execute() async {
    await ProjectCreator(toolkit).setup(
      git: argResults!.flag('git'),
      pub: argResults!.flag('pub'),
      doctor: argResults!.flag('doctor'),
    );
    return ExitCodes.success;
  }
}

class ConfigInitCommand extends ToolkitCommand {
  @override
  String get name => 'init';
  @override
  String get description => 'Create flutter_toolkit.yaml with the defaults.';

  @override
  Future<int> execute() async {
    if (File(toolkit.path(ToolkitConfig.fileName)).existsSync()) {
      throw ToolkitException('${ToolkitConfig.fileName} already exists.');
    }
    toolkit.write(ToolkitConfig.fileName, starterConfig);
    if (!toolkit.dryRun) {
      toolkit.logger.success('Created ${ToolkitConfig.fileName}');
    }
    return ExitCodes.success;
  }
}

class ConfigValidateCommand extends ToolkitCommand {
  @override
  String get name => 'validate';
  @override
  String get description => 'Check flutter_toolkit.yaml for mistakes.';

  @override
  Future<int> execute() async {
    if (!File(toolkit.configPath).existsSync()) {
      throw ToolkitException(
        '${toolkit.configPath} does not exist. Create it with '
        '"flutter-toolkit config init".',
        exitCode: ExitCodes.config,
      );
    }
    toolkit.config;
    toolkit.logger.success('${p.basename(toolkit.configPath)} is valid');
    return ExitCodes.success;
  }
}

class CiInitCommand extends ToolkitCommand {
  CiInitCommand() {
    argParser
      ..addFlag(
        'release',
        defaultsTo: true,
        help: 'Also create the workflow that drafts GitHub releases.',
      )
      ..addFlag(
        'force',
        negatable: false,
        help: 'Replace existing workflow files of the same name.',
      );
  }

  @override
  String get name => 'init';
  @override
  String get description => 'Create GitHub Actions workflows for the project.';

  @override
  Future<int> execute() async {
    await initializeCi(
      toolkit,
      release: argResults!.flag('release'),
      force: argResults!.flag('force'),
    );
    return ExitCodes.success;
  }
}
