import 'dart:io';

import 'package:flutter_devops_toolkit/src/core/process_runner.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../helpers.dart';

/// These tests run the real git in temporary repositories.
void main() {
  // Git sets these when the tests themselves run inside a hook.
  final environment = {
    for (final e in Platform.environment.entries)
      if (!e.key.startsWith('GIT_')) e.key: e.value,
  };

  ProcessResult git(
    String root,
    List<String> arguments, {
    Map<String, String> extra = const {},
  }) => Process.runSync(
    'git',
    arguments,
    workingDirectory: root,
    environment: {...environment, ...extra},
    includeParentEnvironment: false,
  );

  void must(ProcessResult result) =>
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');

  String repository(Map<String, String> files) {
    final root = project(files);
    for (final arguments in [
      ['init', '-q', '-b', 'main'],
      ['config', 'user.name', 'Test'],
      ['config', 'user.email', 'test@example.com'],
      ['config', 'commit.gpgsign', 'false'],
      ['config', 'core.autocrlf', 'false'],
      ['add', '-A'],
      ['commit', '-q', '-m', 'feat: first'],
    ]) {
      must(git(root, arguments));
    }
    return root;
  }

  Future<CliResult> run(String root, List<String> arguments) =>
      cli(arguments, root: root, processes: SystemProcessRunner());

  const files = {
    'pubspec.yaml':
        'name: demo\nversion: 1.0.0\nenvironment:\n  sdk: ^3.14.0\n',
    'lib/a.dart': 'int a = 1;\n',
    'flutter_toolkit.yaml': 'hooks: {pre_commit: [format], pre_push: [branch]}',
  };

  group('release', () {
    test('prepare, validate, tag, then the next version', () async {
      final root = repository(files);
      expect((await run(root, ['release', 'validate'])).code, 1);

      final prepared = await run(root, ['release', 'prepare']);
      expect(prepared.code, 0, reason: prepared.err);
      expect(read(root, 'CHANGELOG.md'), contains('### Added\n\n- first ('));
      expect(exists(root, 'dist/1.0.0/RELEASE_NOTES.md'), isTrue);

      final dirty = await run(root, ['release', 'tag']);
      expect(dirty.code, 1);
      expect(dirty.err, contains('uncommitted'));

      must(git(root, ['add', 'pubspec.yaml', 'CHANGELOG.md']));
      must(git(root, ['commit', '-q', '-m', 'chore(release): 1.0.0']));
      final dryRun = await run(root, ['release', 'tag', '-n']);
      expect(dryRun.code, 0, reason: dryRun.err);
      expect(git(root, ['tag']).stdout, isEmpty);
      expect((await run(root, ['release', 'tag'])).code, 0);
      expect('${git(root, ['tag']).stdout}'.trim(), 'v1.0.0');

      expect((await run(root, ['release', 'validate'])).code, 1);
      expect((await run(root, ['release', 'prepare'])).code, 1);

      writeFiles(root, {'lib/b.dart': 'int b = 1;\n'});
      must(git(root, ['add', '-A']));
      must(git(root, ['commit', '-q', '-m', 'fix: second']));
      expect(
        (await run(root, ['release', 'prepare', '--bump', 'minor'])).code,
        0,
      );
      expect(read(root, 'pubspec.yaml'), contains('version: 1.1.0\n'));
      final notes = await run(root, ['release', 'notes']);
      expect(notes.out, contains('second'));
      expect(notes.out, isNot(contains('- first')));
    });
  });

  test('git validate checks the branch and a range', () async {
    final root = repository(files);
    expect((await run(root, ['git', 'validate'])).code, 0);
    must(git(root, ['checkout', '-q', '-b', 'stuff']));
    expect((await run(root, ['git', 'validate'])).code, 1);
    must(git(root, ['checkout', '-q', '-b', 'feature/x']));
    must(git(root, ['commit', '-q', '--allow-empty', '-m', 'did things']));
    must(git(root, ['commit', '-q', '--allow-empty', '-m', 'fix: ok']));
    expect((await run(root, ['git', 'validate'])).code, 0);
    final range = await run(root, ['git', 'validate', '--range', 'main..HEAD']);
    // Commits outside the project folder count too, even empty ones.
    expect(range.code, 1, reason: range.out);
  });

  test('ci init writes workflows for a project in a subfolder', () async {
    final root = repository({
      'README.md': '',
      'apps/demo/pubspec.yaml': appPubspec,
      'apps/demo/lib/main.dart': '',
    });
    final app = p.join(root, 'apps', 'demo');
    expect((await run(app, ['ci', 'init'])).code, 0);
    expect(
      read(root, '.github/workflows/flutter-ci.yml'),
      contains("working-directory: 'apps/demo'"),
    );
    expect((await run(app, ['ci', 'init'])).code, 1);
    expect((await run(app, ['ci', 'init', '--force'])).code, 0);
  });

  group('hooks', () {
    /// A PATH where `flutter-toolkit` runs this source code.
    Map<String, String> withToolkit() {
      final bin = project({});
      final script = p.absolute('bin', 'flutter_toolkit.dart');
      final dart = Platform.resolvedExecutable;
      // The same kind of file that pub creates on each system.
      final file =
          File(
            p.join(bin, 'flutter-toolkit${Platform.isWindows ? '.bat' : ''}'),
          )..writeAsStringSync(
            Platform.isWindows
                ? '@echo off\r\n"$dart" "$script" %*\r\n'
                : '#!/bin/sh\nexec "$dart" "$script" "\$@"\n',
          );
      if (!Platform.isWindows) Process.runSync('chmod', ['+x', file.path]);
      final name = environment.keys.firstWhere(
        (k) => k.toUpperCase() == 'PATH',
      );
      return {
        name: '$bin${Platform.isWindows ? ';' : ':'}${environment[name]}',
      };
    }

    test('reject bad commits and accept good ones', () async {
      final root = repository(files);
      expect((await run(root, ['hooks', 'install'])).code, 0);
      final extra = withToolkit();
      ProcessResult commit(String message) =>
          git(root, ['commit', '-q', '-m', message], extra: extra);

      writeFiles(root, {'lib/a.dart': 'int   a=1;\n'});
      must(git(root, ['add', '-A']));
      final unformatted = commit('feat: ok');
      expect(unformatted.exitCode, isNot(0));
      expect(
        '${unformatted.stdout}${unformatted.stderr}',
        contains('need "flutter-toolkit format"'),
      );

      writeFiles(root, {'lib/a.dart': 'int a = 2;\n'});
      must(git(root, ['add', '-A']));
      final badMessage = commit('changed things');
      expect(badMessage.exitCode, isNot(0));
      expect(
        '${badMessage.stdout}${badMessage.stderr}',
        contains('required format'),
      );
      must(commit('fix: change a'));
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('keep and restore a hook of the user', () async {
      final root = repository(files);
      const mine = '#!/bin/sh\necho mine\n';
      writeFiles(root, {'.git/hooks/pre-commit': mine});

      expect((await run(root, ['hooks', 'install', '-n'])).code, 0);
      expect(read(root, '.git/hooks/pre-commit'), mine);

      expect((await run(root, ['hooks', 'install'])).code, 0);
      expect(read(root, '.git/hooks/pre-commit.user'), mine);
      // A second install must not mistake our hook for the user's.
      expect((await run(root, ['hooks', 'install'])).code, 0);
      expect(read(root, '.git/hooks/pre-commit.user'), mine);

      expect((await run(root, ['hooks', 'uninstall'])).code, 0);
      expect(read(root, '.git/hooks/pre-commit'), mine);
      expect(exists(root, '.git/hooks/pre-commit.user'), isFalse);
      expect(exists(root, '.git/hooks/pre-push'), isFalse);
    });

    test('leave a shared hooks folder alone', () async {
      final root = repository(files);
      final shared = project({});
      must(git(root, ['config', 'core.hooksPath', shared]));
      expect((await run(root, ['hooks', 'install'])).code, 1);
      expect(Directory(shared).listSync(), isEmpty);
    });
  });
}
