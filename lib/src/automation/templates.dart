import '../core/project.dart';

/// File contents the toolkit generates. They live in code so that they also
/// work in compiled executables, which cannot read package assets.
const starterConfig = r'''
# Settings for flutter-toolkit. Every key is optional; these are the defaults.
# Reference: https://github.com/PushparajManickam/flutter_devops_toolkit/blob/main/docs/configuration.md

flutter:
  # version: 3.35.3        # Pin the SDK; "setup" selects it with FVM.
  fvm: auto                # auto | always | never

quality:
  checks: [structure, dependencies, format, analyze, outdated]
  required_paths: []
  ignore_dependencies: []  # Packages used without an import.

analysis:                  # Lint rules themselves belong in analysis_options.yaml.
  analyzer: auto           # auto | flutter | dart | both
  fatal_infos: true
  fatal_warnings: true

test:
  integration: false       # Also run integration_test/ with a plain "test".
  # device: windows        # Device for integration tests.

coverage:
  enabled: false           # Measure coverage on every "test".
  minimum: 0               # Fail below this percentage.
  exclude: []              # File endings, such as _page.dart

build:
  targets: []              # Used by "build all", such as [android-apk, web]
  mode: release            # debug | profile | release
  flavors: []
  environments: {}         # Such as { dev: env/dev.json }
  output_dir: dist

release:
  tag_prefix: v
  changelog: CHANGELOG.md

hooks:
  pre_commit: [format, analyze]    # branch, format, analyze
  pre_push: [branch, test]         # branch, test
  commit_message: true
  staged_only: true

ci:
  branches: [main]
  builds: [android-apk, web]
''';

const gitignoreEntries = [
  '.dart_tool/',
  'build/',
  'coverage/',
  'dist/',
  '.toolkit/',
  '.fvm/',
  '# Secrets',
  '.env',
  '*.jks',
  '*.keystore',
  'key.properties',
];

String analysisOptions({required bool flutterLints}) =>
    '''
${flutterLints ? 'include: package:flutter_lints/flutter.yaml\n\n' : ''}analyzer:
  language:
    strict-casts: true
    strict-raw-types: true

linter:
  rules:
    - directives_ordering
    - prefer_final_locals
    - prefer_single_quotes
    - unawaited_futures
''';

String readme(String name, ProjectType type, String description) {
  final run = type == ProjectType.app ? '\nflutter run' : '';
  final structure = type == ProjectType.app
      ? '''

## Structure

| Folder | Contents |
| --- | --- |
| `lib/core/` | App-wide code: configuration, networking, errors |
| `lib/features/` | One folder per feature |
| `lib/shared/` | Widgets and helpers used by several features |
| `test/unit/`, `test/widget/` | Tests by kind |
'''
      : '';
  return '''
# $name

$description

## Getting started

```sh
flutter pub get$run
```

## Development

These commands need [flutter-toolkit](https://github.com/PushparajManickam/flutter_devops_toolkit).

```sh
flutter-toolkit quality          # Formatting, analysis and dependencies
flutter-toolkit test --coverage  # Tests with coverage
flutter-toolkit hooks install    # Run the checks on commit and push
```
$structure''';
}
