/// Process exit codes used by every command.
abstract final class ExitCodes {
  static const success = 0;

  /// A check, test or build ran and failed.
  static const failure = 1;

  /// The command line was wrong.
  static const usage = 64;

  /// A required tool or operating system is not available.
  static const unavailable = 69;

  /// A bug in the toolkit.
  static const software = 70;

  /// `flutter_toolkit.yaml` or `pubspec.yaml` is invalid.
  static const config = 78;
}

/// An expected failure, shown to the user without a stack trace.
class ToolkitException implements Exception {
  ToolkitException(this.message, {this.exitCode = ExitCodes.failure});

  final String message;
  final int exitCode;

  @override
  String toString() => message;
}
