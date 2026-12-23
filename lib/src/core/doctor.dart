import '../reporting/report.dart';
import 'exceptions.dart';
import 'toolkit.dart';

/// Checks the tools and files that the other commands rely on.
Future<Report> runDoctor(Toolkit toolkit) async {
  Future<Check> tool(
    String name,
    List<String> command,
    String help, {
    bool required = true,
  }) async {
    if (toolkit.processes.which(command.first) == null) {
      return Check(
        name,
        required ? CheckStatus.failed : CheckStatus.warning,
        'not found on PATH. $help',
      );
    }
    final output = await toolkit.query(command);
    // java prints its version to stderr.
    final text = '${output.stdout}\n${output.stderr}'.trim();
    return Check(
      name,
      output.ok
          ? CheckStatus.passed
          : required
          ? CheckStatus.failed
          : CheckStatus.warning,
      output.ok ? text.split('\n').first.trim() : 'failed: $text',
    );
  }

  final checks = <Check>[];
  var flutter = ['flutter'];
  var dart = ['dart'];
  try {
    flutter = toolkit.flutter([]);
    dart = toolkit.dart([]);
    checks.add(Check('configuration', CheckStatus.passed, 'valid'));
  } on ToolkitException catch (e) {
    checks.add(Check('configuration', CheckStatus.failed, e.message));
  }

  final flutterCheck = await tool('Flutter', [
    ...flutter,
    '--version',
  ], 'Install it: https://docs.flutter.dev/get-started/install');
  checks
    ..add(flutterCheck)
    ..add(await tool('Dart', [...dart, '--version'], 'It comes with Flutter.'))
    ..add(
      await tool('Git', [
        'git',
        '--version',
      ], 'Install it: https://git-scm.com'),
    )
    ..add(
      await tool(
        'GitHub CLI',
        ['gh', '--version'],
        'Only needed to create releases: https://cli.github.com',
        required: false,
      ),
    )
    ..add(
      await tool(
        'FVM',
        ['fvm', '--version'],
        'Only needed to pin a Flutter version: https://fvm.app',
        required: false,
      ),
    )
    ..add(
      await tool(
        'Java',
        ['java', '-version'],
        'Only needed for Android; Android Studio includes one.',
        required: false,
      ),
    );

  if (checks.first.status == CheckStatus.passed) {
    final wanted = toolkit.config.flutterVersion;
    if (wanted != null && flutterCheck.status == CheckStatus.passed) {
      final active = flutterCheck.message.split(' ').elementAtOrNull(1);
      checks.add(
        active == wanted
            ? Check('Flutter version', CheckStatus.passed, 'matches $wanted')
            : Check(
                'Flutter version',
                CheckStatus.failed,
                'flutter.version is $wanted but $active is active; run '
                    '"flutter-toolkit setup"',
              ),
      );
    }
    try {
      final project = toolkit.project;
      checks.add(
        Check(
          'project',
          CheckStatus.passed,
          '${project.name} (${project.type.name})',
        ),
      );
    } on ToolkitException {
      checks.add(
        Check('project', CheckStatus.skipped, 'no pubspec.yaml in this folder'),
      );
    }
  }
  return Report('Toolkit doctor', checks);
}
