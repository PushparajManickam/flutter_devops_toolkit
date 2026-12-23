# Commands

Run `flutter-toolkit help <command>` for the built-in help.

## Global options

These work before or after the command name.

| Option | Meaning |
| --- | --- |
| `-C`, `--project-dir <folder>` | Project folder instead of the current one |
| `--config <file>` | Configuration file instead of `flutter_toolkit.yaml` |
| `-n`, `--dry-run` | Print commands and file changes without performing them |
| `-v`, `--verbose` | Print every command and its output |
| `-q`, `--quiet` | Print only errors |
| `--log-file <file>` | Also append all output to a file |
| `--no-color` | No colors; the `NO_COLOR` variable works too |
| `--version`, `-h`, `--help` | Print the version or help |

A dry run still executes commands that only read, such as `git status`. Its exit
code says nothing about the quality of the project, because no check runs.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Success |
| 1 | A check, test or build failed |
| 64 | Wrong command line |
| 69 | A tool is missing, or this system cannot build the target |
| 70 | A bug in the toolkit; please report it |
| 78 | Invalid `flutter_toolkit.yaml` or `pubspec.yaml` |

## Reports

Checks, tests and builds write `.toolkit/reports/<name>.json` for programs and
`<name>.md` for people. Build logs go to `.toolkit/logs/`. Git ignores the folder
automatically.

## doctor

Checks Flutter, Dart, Git and the configuration. GitHub CLI, FVM and Java are
optional and only give a warning. If `flutter.version` is set, the active version
must match.

## create

```sh
flutter-toolkit create app my_app --org com.acme --platforms android,ios,web
flutter-toolkit create package my_widgets
flutter-toolkit create plugin my_plugin --destination packages/my_plugin
```

| Option | Meaning |
| --- | --- |
| `-d`, `--destination` | Folder of the project; default `./<name>` |
| `--org` | Organization; default `com.example` |
| `--platforms` | Comma-separated platforms (app and plugin) |
| `--description` | Text for `pubspec.yaml` and the README |
| `--flutter-version` | Create with this version and pin it with FVM, which downloads it if needed |
| `--no-git`, `--no-pub` | Skip `git init` or installing dependencies |
| `--doctor` | Run `flutter doctor` at the end |

The command runs `flutter create`, then adds stricter lints, a README,
`.gitignore` entries and `flutter_toolkit.yaml`. Apps also get `lib/core`,
`lib/features`, `lib/shared`, `test/unit` and `test/widget`. It refuses a folder
that already has content.

## setup

Prepares an existing project: adds `flutter_toolkit.yaml`,
`analysis_options.yaml`, `README.md` and `.gitignore` entries where missing, runs
`git init` outside a repository, selects `flutter.version` with FVM, installs
dependencies and runs `flutter doctor`. It never replaces a file.
Options: `--no-git`, `--no-pub`, `--no-doctor`.

## config

`config init` creates `flutter_toolkit.yaml` with all defaults. `config validate`
checks it.

## quality, format, analyze, dependencies

```sh
flutter-toolkit quality
flutter-toolkit quality --fix
flutter-toolkit format --check
flutter-toolkit dependencies --no-outdated
```

| Check | Fails when | Warns when |
| --- | --- | --- |
| `structure` | A file in `quality.required_paths` is missing | A usual file is missing |
| `dependencies` | An imported package is undeclared, or `lib/` uses a dev dependency | A package looks unused, accepts any version or follows a Git branch |
| `format` | A file is not formatted; generated files are ignored | |
| `analyze` | The analyzer reports a fatal issue | It reports other issues |
| `outdated` | Never | Newer versions exist |

- `--fix` applies `dart fix` and formatting to your source files.
- Nothing ever changes the versions of your dependencies.
- "Looks unused" means that no Dart file imports the package. Packages used only
  through native code or assets need an entry in `quality.ignore_dependencies`.

## test

```sh
flutter-toolkit test
flutter-toolkit test unit
flutter-toolkit test widget
flutter-toolkit test integration
flutter-toolkit test --coverage
```

Without a kind, all of `test/` runs. Files in `test/unit/` and `test/widget/`
belong to that kind; elsewhere, a file that calls `testWidgets` is a widget test.
Integration tests run from `integration_test/` and need a device. Asking for a kind
that has no tests is a failure, so that CI cannot pass by accident.

`--coverage` writes `coverage/lcov.info` and compares line coverage with
`coverage.minimum`. Generated files do not count. As usual in Flutter, neither do
files that no test loads.

## build

```sh
flutter-toolkit build android-apk
flutter-toolkit build android-aab --flavor production --env production
flutter-toolkit build web --mode profile -- --wasm
flutter-toolkit build all
```

| Option | Meaning |
| --- | --- |
| `-m`, `--mode` | `debug`, `profile` or `release` |
| `--flavor` | Flavor, for Android, iOS and macOS |
| `-e`, `--env` | Environment file from `build.environments` |
| `-t`, `--target-file` | Entry point, such as `lib/main_dev.dart` |
| `--build-name`, `--build-number` | Override the version |
| `--dart-define KEY=VALUE` | Build constant; repeatable |
| `--codesign` | Sign the iOS app (`ios` and `all`) |
| `-- <arguments>` | Pass anything else to `flutter build` |

Output goes to `dist/<version>/<target>[-flavor]-<mode>/`. That folder is replaced
by the next build of the same kind. If Flutter reports success but the expected
output does not exist, the build counts as failed.

Android signing follows your Gradle configuration. The template of Flutter signs
release builds with the debug key, which stores do not accept.

## release

```sh
flutter-toolkit release prepare --bump minor
flutter-toolkit release validate
flutter-toolkit release notes
flutter-toolkit release tag
```

- `prepare` changes the version (`--bump major|minor|patch|build` or
  `--set-version 2.0.0+14`), adds a changelog section from the commits since the
  last tag, and writes `dist/<version>/RELEASE_NOTES.md`. Text under "Unreleased"
  moves into the new section. Commit the result yourself.
- `validate` checks the version, build number (apps), order of versions, changelog
  and a clean working tree. It lists builds of the version.
- `notes` writes and prints the notes again.
- `tag` creates an annotated tag if `validate` passes.

Nothing is pushed or uploaded. `prepare` prints the remaining commands.

## hooks

`hooks install` adds three hooks, `hooks uninstall` removes them.

| Hook | Checks by default |
| --- | --- |
| `pre-commit` | Format of staged files, static analysis |
| `commit-msg` | [Conventional Commits](https://www.conventionalcommits.org) format |
| `pre-push` | Branch name, tests |

An existing hook is renamed to `<name>.user`, runs first, and gets its name back on
uninstall. If `core.hooksPath` points outside the repository, nothing changes.
`hooks run pre-commit` runs the checks by hand.

The format check reads files from disk, so a partly staged file is checked with its
unstaged changes.

## git validate

Checks the current branch and last commit. `--branch`, `--message` and
`--range origin/main..HEAD` check something else, for example in CI.

## ci init

Creates `flutter-ci.yml` and `flutter-release.yml`. See [ci-cd.md](ci-cd.md).
`--no-release` leaves out the second file; `--force` replaces existing files.
