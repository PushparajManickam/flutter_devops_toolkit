import 'package:args/command_runner.dart';

import '../cli.dart';
import '../core/exceptions.dart';
import '../core/toolkit.dart';
import '../reporting/report.dart';

/// Base of every command: gives access to the [toolkit] and rejects
/// arguments that would otherwise be ignored silently.
abstract class ToolkitCommand extends Command<int> {
  Toolkit get toolkit => (runner! as ToolkitRunner).toolkitFor(globalResults!);

  /// Names of the accepted positional arguments, for the usage line.
  List<String> get positionals => const [];

  @override
  String get invocation => [
    'flutter-toolkit',
    if (parent != null) parent!.name,
    name,
    ...positionals,
    '[options]',
  ].join(' ');

  @override
  Future<int> run() {
    final extra = argResults!.rest.skip(positionals.length);
    if (extra.isNotEmpty) usageException('Unexpected argument: ${extra.first}');
    return execute();
  }

  Future<int> execute();

  String? positional(int index) => argResults!.rest.elementAtOrNull(index);

  int publish(Report report, String fileName) {
    report.publish(toolkit, fileName);
    return report.passed ? ExitCodes.success : ExitCodes.failure;
  }
}

/// A command that only groups others, such as `release`.
class CommandGroup extends Command<int> {
  CommandGroup(this.name, this.description, List<ToolkitCommand> commands) {
    commands.forEach(addSubcommand);
  }

  @override
  final String name;
  @override
  final String description;
}
