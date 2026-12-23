import 'package:flutter_devops_toolkit/src/automation/templates.dart';
import 'package:flutter_devops_toolkit/src/configuration/config.dart';
import 'package:flutter_devops_toolkit/src/core/exceptions.dart';
import 'package:test/test.dart';

Matcher fails(String text) => throwsA(
  isA<ToolkitException>()
      .having((e) => e.exitCode, 'exitCode', ExitCodes.config)
      .having((e) => e.message, 'message', contains(text)),
);

void main() {
  test('an empty file gives the defaults', () {
    final config = ToolkitConfig.parse('');
    expect(config.fvm, FvmMode.auto);
    expect(config.qualityChecks, qualityCheckNames);
    expect(config.buildMode, BuildMode.release);
    expect(config.tagPrefix, 'v');
  });

  test('the starter file is valid and states the real defaults', () {
    final starter = ToolkitConfig.parse(starterConfig);
    final defaults = ToolkitConfig.parse('');
    expect(starter.qualityChecks, defaults.qualityChecks);
    expect(starter.fatalInfos, defaults.fatalInfos);
    expect(starter.preCommit, defaults.preCommit);
    expect(starter.prePush, defaults.prePush);
    expect(starter.ciBuilds, defaults.ciBuilds);
    expect(starter.buildOutput, defaults.buildOutput);
  });

  test('reads values', () {
    final config = ToolkitConfig.parse('''
flutter: {version: 3.50.4, fvm: always}
coverage: {minimum: 82.5}
build:
  targets: [web]
  environments: {dev: env/dev.json}
''');
    expect(config.flutterVersion, '3.50.4');
    expect(config.coverageMinimum, 82.5);
    expect(config.buildEnvironments, {'dev': 'env/dev.json'});
  });

  final invalid = {
    'coverage: {minimum: 120}': 'coverage.minimum must be a number',
    'flutter: {version: 3.50}': 'must be a full version',
    'flutter: {fvm: maybe}': 'must be one of auto, always, never',
    'build: {targets: [tizen]}': '"tizen" is not one of',
    'build: {output_dir: ../out}': 'inside the project',
    r'build: {output_dir: "C:\\out"}': 'inside the project',
    'build: {output_dir: .}': 'inside the project',
    'quality: {cheks: []}': 'unknown key; expected one of checks',
    'qualiti: {}': 'unknown key',
    'hooks: {commit_message: sometimes}': 'must be true or false',
    'hooks: {commit_pattern: "("}': 'regular expression',
    'quality: yes please': 'must be a section',
    '- list': 'sections',
    'a: [': 'not valid YAML',
  };
  invalid.forEach((source, message) {
    test('rejects $source', () {
      expect(() => ToolkitConfig.parse(source), fails(message));
    });
  });

  test('reports all problems with their lines', () {
    expect(
      () => ToolkitConfig.parse('test:\n  integration: 1\n  wrong: 2\n'),
      fails('line 2: test.integration'),
    );
    expect(
      () => ToolkitConfig.parse('test:\n  integration: 1\n  wrong: 2\n'),
      fails('line 3: test.wrong'),
    );
  });
}
