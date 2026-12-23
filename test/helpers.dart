import 'dart:io';

import 'package:flutter_devops_toolkit/src/cli.dart';
import 'package:flutter_devops_toolkit/src/core/process_runner.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// Records commands instead of running them.
class FakeProcessRunner implements ProcessRunner {
  FakeProcessRunner({this.missing = const {}, this.onRun});

  final Set<String> missing;
  final ProcessOutput? Function(List<String> command, String directory)? onRun;
  final List<List<String>> commands = [];

  List<String> get lines => [for (final c in commands) c.join(' ')];

  @override
  String? which(String executable) =>
      missing.contains(executable) ? null : '/bin/$executable';

  @override
  Future<ProcessOutput> run(
    List<String> command, {
    required String workingDirectory,
    Map<String, String>? environment,
    void Function(String line)? onLine,
  }) async {
    commands.add(command);
    final output =
        onRun?.call(command, workingDirectory) ?? ProcessOutput(0, '');
    output.stdout.split('\n').forEach((line) => onLine?.call(line));
    return output;
  }
}

typedef CliResult = ({int code, String out, String err});

/// Runs the CLI in memory.
Future<CliResult> cli(
  List<String> arguments, {
  required String root,
  ProcessRunner? processes,
  String? operatingSystem,
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final code = await ToolkitRunner(
    out: out,
    err: err,
    processes: processes ?? FakeProcessRunner(),
    operatingSystem: operatingSystem,
  ).execute(['--project-dir', root, ...arguments]);
  return (code: code, out: '$out', err: '$err');
}

const appPubspec = '''
name: demo
version: 1.2.3+4 # keep me
dependencies:
  flutter:
    sdk: flutter
dev_dependencies:
  flutter_test:
    sdk: flutter
''';

/// A temporary folder with [files], deleted after the test.
String project(Map<String, String> files) {
  final directory = Directory.systemTemp.createTempSync('toolkit test ');
  addTearDown(() => directory.deleteSync(recursive: true));
  // Resolves /tmp links on macOS and short names on Windows.
  final root = directory.resolveSymbolicLinksSync();
  writeFiles(root, files);
  return root;
}

void writeFiles(String root, Map<String, String> files) {
  for (final MapEntry(:key, :value) in files.entries) {
    File(p.join(root, key))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(value);
  }
}

String read(String root, String path) =>
    File(p.join(root, path)).readAsStringSync();

bool exists(String root, String path) =>
    FileSystemEntity.typeSync(p.join(root, path)) !=
    FileSystemEntityType.notFound;
