import '../core/exceptions.dart';
import '../git/hook_service.dart';
import '../release/release_service.dart';
import 'toolkit_command.dart';

class HooksInstallCommand extends ToolkitCommand {
  @override
  String get name => 'install';
  @override
  String get description =>
      'Install the Git hooks. Existing hooks keep running.';

  @override
  Future<int> execute() async {
    await HookService(toolkit).install();
    return ExitCodes.success;
  }
}

class HooksUninstallCommand extends ToolkitCommand {
  @override
  String get name => 'uninstall';
  @override
  String get description => 'Remove the Git hooks and restore earlier ones.';

  @override
  Future<int> execute() async {
    await HookService(toolkit).uninstall();
    return ExitCodes.success;
  }
}

class HooksRunCommand extends ToolkitCommand {
  @override
  String get name => 'run';
  @override
  String get description => 'Run the checks of one hook by hand.';
  @override
  List<String> get positionals => ['<${HookService.names.join('|')}>'];

  // Git passes hook-specific arguments after the name.
  @override
  Future<int> run() => execute();

  @override
  Future<int> execute() async {
    final hook = positional(0);
    if (!HookService.names.contains(hook)) {
      usageException('Name a hook: ${HookService.names.join(', ')}');
    }
    final report = await HookService(
      toolkit,
    ).run(hook!, argResults!.rest.skip(1).toList());
    return publish(report, 'hook-$hook');
  }
}

class GitValidateCommand extends ToolkitCommand {
  GitValidateCommand() {
    argParser
      ..addOption('branch', help: 'Check this name, not the current branch.')
      ..addOption('message', help: 'Check this commit message.')
      ..addOption(
        'range',
        help: 'Check all commits in a range, such as origin/main..HEAD.',
      );
  }

  @override
  String get name => 'validate';
  @override
  String get description => 'Check the branch name and commit messages.';

  @override
  Future<int> execute() async {
    final report = await HookService(toolkit).validate(
      branch: argResults!.option('branch'),
      message: argResults!.option('message'),
      range: argResults!.option('range'),
    );
    return publish(report, 'git');
  }
}

class ReleaseValidateCommand extends ToolkitCommand {
  @override
  String get name => 'validate';
  @override
  String get description => 'Check whether the project is ready to be tagged.';

  @override
  Future<int> execute() async =>
      publish(await ReleaseService(toolkit).validate(), 'release');
}

class ReleasePrepareCommand extends ToolkitCommand {
  ReleasePrepareCommand() {
    argParser
      ..addOption(
        'bump',
        allowed: [for (final part in Bump.values) part.name],
        help: 'Part of the version to increase.',
      )
      ..addOption('set-version', help: 'Exact new version, such as 2.0.0+14.');
  }

  @override
  String get name => 'prepare';
  @override
  String get description =>
      'Update the version, changelog and release notes. Commits nothing.';

  @override
  Future<int> execute() async {
    final bump = argResults!.option('bump');
    final version = argResults!.option('set-version');
    if (bump != null && version != null) {
      usageException('Use either --bump or --set-version.');
    }
    await ReleaseService(toolkit).prepare(
      part: bump == null ? null : Bump.values.byName(bump),
      newVersion: version,
    );
    return ExitCodes.success;
  }
}

class ReleaseNotesCommand extends ToolkitCommand {
  @override
  String get name => 'notes';
  @override
  String get description => 'Write and print the notes of the current version.';

  @override
  Future<int> execute() async {
    toolkit.logger.result(await ReleaseService(toolkit).notes());
    return ExitCodes.success;
  }
}

class ReleaseTagCommand extends ToolkitCommand {
  @override
  String get name => 'tag';
  @override
  String get description =>
      'Create the version tag if validation passes. Does not push it.';

  @override
  Future<int> execute() async =>
      publish(await ReleaseService(toolkit).tag(), 'release');
}
