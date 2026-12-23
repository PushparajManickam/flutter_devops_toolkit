import 'package:flutter_devops_toolkit/src/automation/ci_templates.dart';
import 'package:flutter_devops_toolkit/src/building/build_target.dart';
import 'package:flutter_devops_toolkit/src/core/project.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  String workflow({
    ProjectType type = ProjectType.app,
    String directory = '.',
    String? version,
  }) => ciWorkflow(
    CiOptions(
      type: type,
      branches: ['main'],
      builds: BuildTarget.values,
      minimumCoverage: 80,
      flutterVersion: version,
      directory: directory,
    ),
  );

  test('every variant is YAML with least privileges', () {
    for (final type in ProjectType.values) {
      for (final directory in ['.', "apps/it's"]) {
        final yaml =
            loadYaml(workflow(type: type, directory: directory)) as Map;
        expect(yaml['permissions'], {'contents': 'read'});
        final jobs = yaml['jobs'] as Map;
        expect(jobs.containsKey('build'), type == ProjectType.app);
      }
    }
  });

  test('platform builds use matching runners', () {
    final yaml = loadYaml(workflow()) as Map;
    final matrix =
        // ignore: avoid_dynamic_calls
        yaml['jobs']['build']['strategy']['matrix']['include'] as List;
    final runners = {
      for (final Map<Object?, Object?> job in matrix.cast())
        job['target']: job['runner'],
    };
    expect(runners['ios'], 'macos-latest');
    expect(runners['windows'], 'windows-latest');
    expect(runners['android-apk'], 'ubuntu-latest');
  });

  test('pins the configured Flutter version', () {
    expect(workflow(version: '3.35.3'), contains("flutter-version: '3.35.3'"));
    expect(workflow(), contains('channel: stable'));
  });

  test('the release workflow only drafts and reuses CI', () {
    final source = releaseWorkflow(tagPrefix: 'v');
    final jobs = (loadYaml(source) as Map)['jobs'] as Map;
    expect((jobs['ci'] as Map)['uses'], './.github/workflows/flutter-ci.yml');
    expect(source, contains('--draft'));
  });
}
