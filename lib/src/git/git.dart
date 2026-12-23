import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/exceptions.dart';
import '../core/toolkit.dart';

/// Read-only Git questions about the project's repository.
class Git {
  Git(this.toolkit);

  final Toolkit toolkit;

  Future<String?> _ask(List<String> arguments) async {
    final output = await toolkit.query(['git', ...arguments]);
    return output.ok ? output.stdout.trim() : null;
  }

  /// Absolute path of the repository, or null outside of one.
  Future<String?> root() async {
    if (toolkit.processes.which('git') == null) return null;
    final path = await _ask(['rev-parse', '--show-toplevel']);
    return path == null || path.isEmpty ? null : p.normalize(path);
  }

  Future<String> requireRoot() async =>
      await root() ??
      (throw ToolkitException(
        '${toolkit.root} is not in a Git repository. Run "git init" first.',
      ));

  /// The project's folder relative to the repository, "." at its top.
  Future<String> projectPrefix() async {
    // Asking Git avoids comparing paths that differ by links or case.
    final prefix = await _ask(['rev-parse', '--show-prefix']) ?? '';
    return prefix.isEmpty ? '.' : p.posix.normalize(prefix);
  }

  /// Null when HEAD is detached, as in many CI checkouts.
  Future<String?> branch() async {
    final name = await _ask(['symbolic-ref', '--short', '-q', 'HEAD']);
    return name == null || name.isEmpty ? null : name;
  }

  Future<List<String>> tags(String prefix) async =>
      _lines(await _ask(['tag', '--list', '$prefix*']));

  Future<List<String>> changes() async =>
      _lines(await _ask(['status', '--porcelain']));

  /// Commits, newest first. [range] is any `git log` revision range.
  /// [projectOnly] leaves out commits that only changed other folders.
  Future<List<Commit>> commits(String range, {bool projectOnly = false}) async {
    final output = await toolkit.query([
      'git',
      'log',
      '--format=%h%x1f%B%x1e',
      range,
      '--',
      if (projectOnly) '.',
    ]);
    if (!output.ok) {
      throw ToolkitException('git log $range failed: ${output.stderr.trim()}');
    }
    return [
      for (final record in output.stdout.split('\x1e'))
        if (record.trim().split('\x1f') case [final hash, final message])
          Commit(hash, message.trim()),
    ];
  }

  Future<bool> hasCommits() async =>
      await _ask(['rev-parse', '--verify', '-q', 'HEAD']) != null;

  /// Staged `.dart` files below the project, relative to it.
  Future<List<String>> stagedDartFiles() async {
    // A partial commit uses a temporary index; the hook passes its path on.
    final index = toolkit.environment['FLUTTER_TOOLKIT_GIT_INDEX'];
    final output = await toolkit.processes.run(
      [
        'git',
        '-c',
        'core.quotePath=false',
        'diff',
        '--cached',
        '--name-only',
        '--relative',
        '--diff-filter=ACMR',
      ],
      workingDirectory: toolkit.root,
      environment: index == null || index.isEmpty
          ? null
          : {'GIT_INDEX_FILE': p.absolute(index)},
    );
    if (!output.ok) {
      throw ToolkitException(
        'Could not list staged files: ${output.stderr.trim()}',
      );
    }
    return [
      for (final path in _lines(output.stdout))
        if (path.endsWith('.dart') && File(toolkit.path(path)).existsSync())
          path,
    ];
  }

  static List<String> _lines(String? text) => [
    for (final line in (text ?? '').split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ];
}

class Commit {
  Commit(this.hash, this.message);

  final String hash;
  final String message;

  String get subject => message.split('\n').first.trim();
}
