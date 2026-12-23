# Flutter DevOps Toolkit

[![CI](https://github.com/PushparajManickam/flutter_devops_toolkit/actions/workflows/ci.yml/badge.svg)](https://github.com/PushparajManickam/flutter_devops_toolkit/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

One command line for the routine work around a Flutter project: create it, check
it, test it, build it, prepare its releases, and set up Git hooks and GitHub
Actions. It runs the official Flutter, Dart and Git tools with consistent
settings, reports and exit codes, on your computer and in CI.

## Features

- **Projects:** create apps, packages and plugins with a standard structure, or
  add the missing files to an existing project.
- **Quality:** formatting, static analysis, dependency problems, outdated
  packages and project structure in one report.
- **Tests:** unit, widget and integration tests with coverage thresholds.
- **Builds:** Android, iOS, web, Windows, Linux and macOS, with flavors,
  environments, logs and sorted output folders.
- **Releases:** version, changelog, release notes and Git tags.
- **Git hooks:** checks on commit and push that keep your existing hooks.
- **CI:** GitHub Actions workflows that work without the toolkit.
- **Safe:** `--dry-run` everywhere. It never upgrades dependencies, pushes,
  deploys or overwrites your files unasked.

## Prerequisites

| Tool | Needed for |
| --- | --- |
| [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or newer; the latest stable version is recommended | Everything |
| [Git](https://git-scm.com) | Installation, hooks and releases |
| [FVM](https://fvm.app) (optional) | Pinning a Flutter version per project |
| [GitHub CLI](https://cli.github.com) (optional) | Creating GitHub releases |

## Install

```sh
dart pub global activate --source git https://github.com/PushparajManickam/flutter_devops_toolkit.git
flutter-toolkit doctor
```

If `flutter-toolkit` is not found, add pub's folder to your PATH:
`%LOCALAPPDATA%\Pub\Cache\bin` on Windows, `$HOME/.pub-cache/bin` on macOS and
Linux. [docs/installation.md](docs/installation.md) has the details, an install
script, updating and uninstalling.

## Quick start

```sh
flutter-toolkit create app my_app --platforms android,ios,web
cd my_app
flutter-toolkit quality
flutter-toolkit test --coverage
flutter-toolkit build web
```

For an existing project:

```sh
cd existing_app
flutter-toolkit --dry-run setup   # See what would happen
flutter-toolkit setup
```

## Commands

| Command | What it does |
| --- | --- |
| `doctor` | Check installed tools and the configuration |
| `create app\|package\|plugin <name>` | Create a project |
| `setup` | Add missing standard files to a project |
| `config init\|validate` | Create or check `flutter_toolkit.yaml` |
| `quality [--fix]` | Run all quality checks |
| `format [--check]` | Format, or only check formatting |
| `analyze` | Run static analysis |
| `dependencies` | Find undeclared, unused and outdated packages |
| `test [unit\|widget\|integration] [--coverage]` | Run tests |
| `build <target>` | Build `android-apk`, `android-aab`, `ios`, `web`, `windows`, `linux`, `macos` or `all` |
| `release prepare\|validate\|notes\|tag` | Prepare and tag a release |
| `hooks install\|uninstall\|run` | Manage Git hooks |
| `git validate` | Check branch name and commit messages |
| `ci init` | Create GitHub Actions workflows |

`--project-dir`, `--dry-run`, `--verbose`, `--quiet`, `--log-file` and `--config`
work with every command. See [docs/commands.md](docs/commands.md) for all options
and exit codes, or run `flutter-toolkit help <command>`.

## Configuration

Everything works without configuration. To change a default, run
`flutter-toolkit config init` and edit `flutter_toolkit.yaml`:

```yaml
flutter:
  version: 3.50.4
coverage:
  enabled: true
  minimum: 80
build:
  targets: [android-aab, web]
  flavors: [staging, production]
  environments:
    staging: env/staging.json
```

Mistakes are reported with their line number. See
[docs/configuration.md](docs/configuration.md) for every key.

## Supported platforms

The toolkit runs on Windows, macOS and Linux. What you can build depends on the
computer, because Flutter needs the platform's own tools:

| Target | Windows | macOS | Linux |
| --- | :-: | :-: | :-: |
| Android, web | Yes | Yes | Yes |
| iOS, macOS | No | Yes | No |
| Windows | Yes | No | No |
| Linux | No | No | Yes |

An unsupported build stops with exit code 69. `ci init` can build every target
on matching GitHub runners.

## Example workflows

**Daily work with hooks**

```sh
flutter-toolkit hooks install
git switch -c feature/login
git commit -am "feat(login): add form"   # Checks format, analysis and message
git push                                  # Checks branch name and tests
```

**Release**

```sh
flutter-toolkit release prepare --bump minor
git add pubspec.yaml CHANGELOG.md
git commit -m "chore(release): 1.1.0"
flutter-toolkit build android-aab
flutter-toolkit release tag
git push origin v1.1.0
```

**Continuous integration**

```sh
flutter-toolkit ci init
```

[examples/sample_app](examples/sample_app) was created with the toolkit, and its
[generated workflow](.github/workflows/flutter-ci.yml) builds it for all targets.

## Troubleshooting

| Problem | Solution |
| --- | --- |
| `flutter-toolkit` is not found | Add pub's `bin` folder to PATH and open a new terminal |
| `"flutter" was not found on PATH` | Run `flutter-toolkit doctor` |
| An argument "contains a character that cmd.exe would interpret" | Put the value in a JSON file and use `--env` |
| A hook blocks an urgent commit | `git commit --no-verify` |

More in [docs/troubleshooting.md](docs/troubleshooting.md).

## Roadmap

1. Publish on pub.dev, so that installation needs no Git URL.
2. JUnit and SARIF reports, to show results inside GitHub pull requests.
3. Workspaces: run a command in every package of a monorepo.
4. Signed release builds in CI from encrypted secrets.
5. Templates for other CI systems, starting with GitLab CI.

## Contributing

Contributions are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md) and the
[Code of Conduct](CODE_OF_CONDUCT.md). Report vulnerabilities as described in
[SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)
