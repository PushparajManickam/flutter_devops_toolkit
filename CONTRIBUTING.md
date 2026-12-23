# Contributing

Bug reports, ideas and pull requests are welcome. For a larger change, please
open an issue first so that we can agree on the direction.

## Set up

You need Git and Dart 3.14 or newer. Flutter is only needed to try the commands
on a Flutter project.

```sh
git clone https://github.com/PushparajManickam/flutter_devops_toolkit.git
cd flutter_devops_toolkit
dart pub get
dart run bin/flutter_toolkit.dart --help
```

On Windows, use a short path such as `C:\dev`. Dart's test runner fails when the
project path is close to 260 characters.

## Before you open a pull request

```sh
dart run bin/flutter_toolkit.dart quality
dart run bin/flutter_toolkit.dart test --coverage
```

- Add a test for each fix or feature. [docs/architecture.md](docs/architecture.md)
  shows where things belong.
- Name branches like `feature/short-name` and commits like
  `feat(build): add x` ([Conventional Commits](https://www.conventionalcommits.org)).
  `dart run bin/flutter_toolkit.dart git validate` checks both.
- Update `docs/` when a command or configuration key changes.
- Think twice before adding a dependency; the package has four.

After changing `lib/src/automation/ci_templates.dart`, regenerate the example,
which CI runs for real:

```sh
dart run bin/flutter_toolkit.dart -C examples/sample_app ci init --no-release --force
```

By contributing you agree that your work is licensed under the
[MIT License](LICENSE), and to follow the [Code of Conduct](CODE_OF_CONDUCT.md).
