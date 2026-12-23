import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/exceptions.dart';
import '../core/toolkit.dart';
import '../quality/quality_service.dart';
import '../reporting/report.dart';
import '../testing/test_service.dart';
import 'git.dart';
import 'git_rules.dart';

/// Installs, removes and runs Git hooks.
///
/// A hook that already exists is renamed to `<name>.user`, keeps running
/// before the toolkit's checks, and gets its name back on uninstall.
class HookService {
  HookService(this.toolkit) : _git = Git(toolkit);

  static const names = ['pre-commit', 'commit-msg', 'pre-push'];
  static const _marker = '# Installed by flutter-toolkit';

  final Toolkit toolkit;
  final Git _git;

  Future<Directory> _directory() async {
    final root = await _git.requireRoot();
    final output = await toolkit.query([
      'git',
      'rev-parse',
      '--git-path',
      'hooks',
    ]);
    final common = await toolkit.query([
      'git',
      'rev-parse',
      '--git-common-dir',
    ]);
    String absolute(String path) =>
        p.normalize(p.join(toolkit.root, path.trim()));
    final hooks = absolute(output.stdout);
    // core.hooksPath can point to hooks shared by every repository.
    if (!p.isWithin(root, hooks) &&
        !p.isWithin(absolute(common.stdout), hooks)) {
      throw ToolkitException(
        'core.hooksPath points outside this repository ($hooks), so a change '
        'would affect other projects. Nothing was changed.',
      );
    }
    return Directory(hooks);
  }

  Future<void> install() async {
    final directory = await _directory();
    final project = await _git.projectPrefix();
    final files = [
      for (final name in names)
        (
          hook: File(p.join(directory.path, name)),
          user: File(p.join(directory.path, '$name.user')),
        ),
    ];
    // Check everything before the first change, so a conflict changes nothing.
    for (final (:hook, :user) in files) {
      if (hook.existsSync() && !_isOurs(hook) && user.existsSync()) {
        throw ToolkitException(
          'Both ${hook.path} and ${user.path} exist. Merge them by hand, '
          'then run this again. Nothing was changed.',
        );
      }
    }
    for (final (:hook, :user) in files) {
      final name = p.basename(hook.path);
      final keepUser = hook.existsSync() && !_isOurs(hook);
      if (toolkit.dryRun) {
        if (keepUser) toolkit.logger.info('[dry-run] keep $name as $name.user');
        toolkit.logger.info('[dry-run] write ${hook.path}');
        continue;
      }
      directory.createSync(recursive: true);
      if (keepUser) {
        hook.renameSync(user.path);
        toolkit.logger.info('Kept your $name hook as $name.user');
      }
      hook.writeAsStringSync(script(name, project));
      if (!Platform.isWindows) {
        await toolkit.processes.run([
          'chmod',
          '+x',
          hook.path,
        ], workingDirectory: toolkit.root);
      }
      toolkit.logger.success('$name hook installed');
    }
  }

  Future<void> uninstall() async {
    final directory = await _directory();
    var found = false;
    for (final name in names) {
      final hook = File(p.join(directory.path, name));
      if (!hook.existsSync() || !_isOurs(hook)) continue;
      found = true;
      if (toolkit.dryRun) {
        toolkit.logger.info('[dry-run] remove ${hook.path}');
        continue;
      }
      hook.deleteSync();
      final user = File('${hook.path}.user');
      if (user.existsSync()) {
        user.renameSync(hook.path);
        toolkit.logger.success('$name hook removed; your own hook is restored');
      } else {
        toolkit.logger.success('$name hook removed');
      }
    }
    if (!found) toolkit.logger.info('No toolkit hooks are installed.');
  }

  static bool _isOurs(File hook) => hook.readAsStringSync().contains(_marker);

  /// The hook file. Git runs it with sh on every system, Windows included.
  static String script(String name, String project) {
    final quoted = "'${project.replaceAll("'", r"'\''")}'";
    return '''
#!/bin/sh
$_marker. Remove with: flutter-toolkit hooks uninstall
hook_dir=\$(dirname "\$0")
if [ -f "\$hook_dir/$name.user" ]; then
  if [ -x "\$hook_dir/$name.user" ]; then
    "\$hook_dir/$name.user" "\$@" || exit \$?
  else
    echo "flutter-toolkit: $name.user is not executable, skipping it" >&2
  fi
fi

# Flutter runs Git in its own SDK folder; these variables would mislead it.
FLUTTER_TOOLKIT_GIT_INDEX=\${GIT_INDEX_FILE:-}
export FLUTTER_TOOLKIT_GIT_INDEX
unset \$(git rev-parse --local-env-vars)

PATH="\$PATH:\$HOME/.pub-cache/bin"
if [ -n "\${LOCALAPPDATA:-}" ] && command -v cygpath >/dev/null 2>&1; then
  PATH="\$PATH:\$(cygpath -u "\$LOCALAPPDATA")/Pub/Cache/bin"
fi
if command -v flutter-toolkit >/dev/null 2>&1; then
  exec flutter-toolkit --project-dir $quoted hooks run $name "\$@"
fi
# On Windows, pub creates a .bat file, which "command -v" does not find.
old_ifs=\$IFS
IFS=:
for dir in \$PATH; do
  if [ -f "\$dir/flutter-toolkit.bat" ]; then
    IFS=\$old_ifs
    exec "\$dir/flutter-toolkit.bat" --project-dir $quoted hooks run $name "\$@"
  fi
done
echo "flutter-toolkit is not on PATH, so the $name checks cannot run." >&2
echo "Install it, or remove this hook: \$0" >&2
exit 1
''';
  }

  /// Runs the checks of one hook. Called by the installed scripts.
  Future<Report> run(String name, List<String> arguments) async {
    final config = toolkit.config;
    final checks = <Check>[];
    switch (name) {
      case 'commit-msg':
        if (config.checkCommitMessage) {
          if (arguments.isEmpty) {
            throw ToolkitException(
              'commit-msg needs the path of the message file.',
              exitCode: ExitCodes.usage,
            );
          }
          checks.add(_messageCheck(File(arguments.first).readAsStringSync()));
        }
      case 'pre-commit':
        for (final check in config.preCommit) {
          checks.add(switch (check) {
            'branch' => await checkBranch(),
            'format' => await _formatCheck(),
            _ => await QualityService(toolkit).analyze(),
          });
        }
      default:
        for (final check in config.prePush) {
          if (check == 'branch') {
            checks.add(await checkBranch());
          } else {
            checks.addAll((await TestService(toolkit).run()).checks);
          }
        }
    }
    return Report('Git hook: $name', checks);
  }

  // shortcut: checks the file on disk, not the staged version; use
  // `git show :file` if partially staged files must be exact.
  Future<Check> _formatCheck() async {
    final quality = QualityService(toolkit);
    return toolkit.config.stagedOnly
        ? quality.checkFormat(await _git.stagedDartFiles())
        : quality.checkFormat();
  }

  Check _messageCheck(String message, [String name = 'commit message']) {
    final problem = commitMessageProblem(message, toolkit.config);
    return problem == null
        ? Check(name, CheckStatus.passed, 'valid')
        : Check(name, CheckStatus.failed, problem);
  }

  Future<Check> checkBranch([String? name]) async {
    final branch = name ?? await _git.branch();
    if (branch == null) {
      return Check('branch', CheckStatus.skipped, 'HEAD is detached');
    }
    final problem = branchNameProblem(branch, toolkit.config);
    return problem == null
        ? Check('branch', CheckStatus.passed, branch)
        : Check('branch', CheckStatus.failed, problem);
  }

  /// Checks the branch and a message, a range of commits, or the last commit.
  Future<Report> validate({
    String? branch,
    String? message,
    String? range,
  }) async {
    await _git.requireRoot();
    final checks = [await checkBranch(branch)];
    if (message != null) {
      checks.add(_messageCheck(message));
    } else if (range != null || await _git.hasCommits()) {
      final commits = await _git.commits(range ?? '-1');
      for (final commit in commits) {
        checks.add(_messageCheck(commit.message, 'commit ${commit.hash}'));
      }
    }
    return Report('Git validation', checks);
  }
}
