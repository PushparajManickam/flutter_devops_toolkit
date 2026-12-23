# Configuration

`flutter_toolkit.yaml` lives next to `pubspec.yaml`. Every key is optional. Unknown
keys and wrong values are errors with exit code 78 and a line number:

```text
[error] Invalid flutter_toolkit.yaml:
  - line 5: coverage.minimum must be a number from 0 to 100, got "120"
```

## Keys

| Key | Default | Meaning |
| --- | --- | --- |
| `flutter.version` | none | Exact SDK version, such as `3.35.3`. `setup` selects it with FVM, `doctor` checks it, and generated workflows use it |
| `flutter.fvm` | `auto` | `auto` uses FVM if it is installed and the project has a `.fvmrc`; or `always`, `never` |
| `project.type` | detected | `app`, `package`, `plugin` or `dart` |
| `quality.checks` | all | Any of `structure`, `dependencies`, `format`, `analyze`, `outdated` |
| `quality.required_paths` | `[]` | Files or folders that must exist |
| `quality.generated_suffixes` | `.g.dart`, `.freezed.dart`, `.mocks.dart`, `.gr.dart` | Generated files, ignored by format and coverage |
| `quality.ignore_dependencies` | `[]` | Packages the dependency check skips |
| `analysis.analyzer` | `auto` | `flutter`, `dart` or `both`; `auto` depends on the project |
| `analysis.fatal_infos` | `true` | Infos fail the check |
| `analysis.fatal_warnings` | `true` | Warnings fail the check |
| `test.integration` | `false` | A plain `test` includes integration tests |
| `test.integration_dir` | `integration_test` | Folder of integration tests |
| `test.device` | none | Device for integration tests |
| `coverage.enabled` | `false` | Measure coverage without `--coverage` |
| `coverage.minimum` | `0` | Minimum line coverage in percent |
| `coverage.exclude` | `[]` | More file endings to leave out |
| `build.targets` | `[]` | Targets of `build all` |
| `build.mode` | `release` | `debug`, `profile` or `release` |
| `build.flavors` | `[]` | Allowed flavors; empty allows any |
| `build.environments` | `{}` | Names of files for `--dart-define-from-file` |
| `build.output_dir` | `dist` | Output folder inside the project |
| `release.tag_prefix` | `v` | Text before the version in tags |
| `release.changelog` | `CHANGELOG.md` | Changelog file |
| `hooks.pre_commit` | `[format, analyze]` | Any of `branch`, `format`, `analyze` |
| `hooks.pre_push` | `[branch, test]` | Any of `branch`, `test` |
| `hooks.commit_message` | `true` | Check commit messages |
| `hooks.staged_only` | `true` | Only check the format of staged files |
| `hooks.commit_pattern` | Conventional Commits | Regular expression for the first line |
| `hooks.branch_pattern` | `main`, `feature/…`, `fix/…` and similar | Regular expression for branch names |
| `ci.branches` | `[main]` | Branches that start CI |
| `ci.builds` | `[android-apk, web]` | Build targets of the generated workflow |

Lint rules belong in `analysis_options.yaml`, where your editor finds them too.

## Example

```yaml
flutter:
  version: 3.35.3
  fvm: auto

quality:
  required_paths: [README.md, CHANGELOG.md]
  ignore_dependencies: [sqlite3_flutter_libs]

coverage:
  enabled: true
  minimum: 80
  exclude: [_page.dart]

build:
  targets: [android-aab, web]
  flavors: [staging, production]
  environments:
    staging: env/staging.json
    production: env/production.json

hooks:
  pre_commit: [format]
  branch_pattern: '^(main|(feature|fix)/PROJ-\d+-[\w-]+)$'

ci:
  branches: [main, develop]
  builds: [android-apk, ios, web]
```

## Environments

An environment file holds build constants that Dart code reads with
`String.fromEnvironment`:

```json
{ "API_URL": "https://staging.example.com" }
```

Users can extract these values from the app, so they must not be secrets.
