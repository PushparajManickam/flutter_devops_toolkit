import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'exceptions.dart';

class ProcessOutput {
  ProcessOutput(this.exitCode, this.stdout, [this.stderr = '']);

  final int exitCode;
  final String stdout;
  final String stderr;

  bool get ok => exitCode == 0;
}

/// The only place the toolkit touches other programs. Tests replace it.
abstract interface class ProcessRunner {
  /// Full path of [executable] on PATH, or null.
  String? which(String executable);

  Future<ProcessOutput> run(
    List<String> command, {
    required String workingDirectory,
    Map<String, String>? environment,
    void Function(String line)? onLine,
  });
}

class SystemProcessRunner implements ProcessRunner {
  SystemProcessRunner({Map<String, String>? environment, bool? isWindows})
    : _environment = environment ?? Platform.environment,
      _isWindows = isWindows ?? Platform.isWindows;

  final Map<String, String> _environment;
  final bool _isWindows;

  @override
  String? which(String executable) {
    final path = _environment.entries
        .where((e) => e.key.toUpperCase() == 'PATH')
        .map((e) => e.value)
        .firstOrNull;
    if (path == null) return null;
    final names = _isWindows
        ? ['$executable.exe', '$executable.bat', '$executable.cmd']
        : [executable];
    for (final directory in path.split(_isWindows ? ';' : ':')) {
      if (directory.isEmpty) continue;
      for (final name in names) {
        final candidate = File(p.join(directory.replaceAll('"', ''), name));
        if (candidate.existsSync()) return candidate.path;
      }
    }
    return null;
  }

  @override
  Future<ProcessOutput> run(
    List<String> command, {
    required String workingDirectory,
    Map<String, String>? environment,
    void Function(String line)? onLine,
  }) async {
    final executable = which(command.first);
    if (executable == null) {
      throw ToolkitException(
        '"${command.first}" was not found on PATH. '
        'Run "flutter-toolkit doctor" to see what is missing.',
        exitCode: ExitCodes.unavailable,
      );
    }
    final arguments = command.sublist(1);
    if (_isWindows) checkBatchArguments(executable, arguments);

    final process = await Process.start(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      environment: environment,
    );
    // No child may wait for an answer: CI and Git hooks have nobody to type it.
    await process.stdin.close();

    final out = StringBuffer();
    final err = StringBuffer();
    Future<void> collect(Stream<List<int>> stream, StringBuffer buffer) =>
        stream
            .transform(const Utf8Decoder(allowMalformed: true))
            .transform(const LineSplitter())
            .forEach((line) {
              buffer.writeln(line);
              onLine?.call(line);
            });
    await Future.wait([
      collect(process.stdout, out),
      collect(process.stderr, err),
    ]);
    return ProcessOutput(
      await process.exitCode,
      out.toString(),
      err.toString(),
    );
  }

  /// Windows runs `.bat` files through cmd.exe, which would interpret these
  /// characters as commands. They cannot be escaped reliably, so refuse them.
  static void checkBatchArguments(String executable, List<String> arguments) {
    final name = p.windows.basename(executable).toLowerCase();
    final usesCmd =
        name.endsWith('.bat') || name.endsWith('.cmd') || name == 'fvm.exe';
    if (!usesCmd) return;
    for (final argument in arguments) {
      if (argument.contains(RegExp(r'[&|<>^%!"\r\n]'))) {
        throw ToolkitException(
          'The argument ${redact(argument)} contains a character that '
          'cmd.exe would interpret (& | < > ^ % ! " or a line break). '
          'For build values, put them in a JSON file and use --env.',
          exitCode: ExitCodes.usage,
        );
      }
    }
  }
}

/// Hides the value of a `--dart-define`, which may be a secret.
String redact(String argument) => argument.replaceFirstMapped(
  RegExp(r'^(--dart-define=[^=]+=).*$', dotAll: true),
  (m) => '${m[1]}***',
);
