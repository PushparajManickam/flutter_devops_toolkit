import 'dart:io';

enum LogLevel { quiet, normal, verbose }

/// Writes results to [out], problems to [err], and everything to [file].
class Logger {
  Logger({
    required this.out,
    required this.err,
    this.level = LogLevel.normal,
    this.color = false,
    this.file,
  });

  final StringSink out;
  final StringSink err;
  final LogLevel level;
  final bool color;
  final File? file;

  void info(String message) => _write(out, message, LogLevel.normal);
  void detail(String message) =>
      _write(out, message, LogLevel.verbose, code: 90);
  void heading(String message) =>
      _write(out, '\n$message', LogLevel.normal, code: 1);
  void success(String message) =>
      _write(out, '[ok] $message', LogLevel.normal, code: 32);
  void warn(String message) =>
      _write(err, '[warn] $message', LogLevel.normal, code: 33);
  void error(String message) =>
      _write(err, '[error] $message', LogLevel.quiet, code: 31);

  /// More about the last [error].
  void errorDetail(String message) => _write(err, message, LogLevel.quiet);

  /// Output the user asked for; printed even with `--quiet`.
  void result(String message) => _write(out, message, LogLevel.quiet);

  void _write(StringSink sink, String message, LogLevel minimum, {int? code}) {
    file?.writeAsStringSync('$message\n', mode: FileMode.append);
    if (level.index < minimum.index) return;
    sink.writeln(
      color && code != null ? '\x1B[${code}m$message\x1B[0m' : message,
    );
  }
}
