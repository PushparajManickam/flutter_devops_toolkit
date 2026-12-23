# Troubleshooting

Start with `flutter-toolkit doctor`. Add `--verbose` to see each command and its
output.

## Installation

**`flutter-toolkit` is not recognized.** Pub's `bin` folder is not on PATH. See
[installation.md](installation.md), then open a new terminal. An editor must be
restarted too.

**The version constraint fails.** The toolkit supports current Flutter only: 3.50 (Dart 3.14)
or newer. Run `flutter upgrade`, or `fvm install stable` and `fvm global stable`.

## Windows

**"contains a character that cmd.exe would interpret".** `flutter` is a batch file
on Windows, and characters such as `&` or `%` could start another command. Put the
value in a JSON file, list it in `build.environments` and use `--env`.

**"Unable to find suitable Visual Studio toolchain" or "No CMAKE_CXX_COMPILER".**
In the Visual Studio Installer, add "Desktop development with C++" with a Windows
SDK.

**The Windows build fails in `INSTALL.vcxproj`.** A build that failed before the
Visual Studio parts were installed leaves wrong CMake settings. Run `flutter clean`.

**`dart test` cannot find a file in a deep folder.** Dart's test runner has problems
with paths near 260 characters. Move the project to a shorter path.

## Hooks

**"flutter-toolkit is not on PATH" on commit.** Git clients with a window may use
another PATH. Restart the client after changing it.

**Skip the hooks once.** Use `git commit --no-verify` or `git push --no-verify`.

**Commits are slow.** Static analysis takes the most time. Set
`hooks.pre_commit: [format]` and leave analysis to CI.

**"core.hooksPath points outside this repository".** You have hooks for all
repositories. To use the toolkit in one of them, run
`git config core.hooksPath .git/hooks` there; your shared hooks then stop running
in that repository.

## Checks

**A package "looks unused" but is needed.** Add it to
`quality.ignore_dependencies`.

**Coverage is lower than expected.** Exclude more generated files with
`coverage.exclude`.

**The Flutter version is wrong.** Run `flutter-toolkit setup` to select
`flutter.version` with FVM, or change the key.

## Builds

The full output is in `.toolkit/logs/`. To see whether the problem comes from the
toolkit, run the printed `flutter build` command directly.

**"can only be built on …".** Flutter needs macOS for iOS and macOS apps, and the
matching system for Windows and Linux apps. Use `ci init` with these targets in
`ci.builds`.

## Report a bug

[Open an issue](https://github.com/PushparajManickam/flutter_devops_toolkit/issues)
with the output of `flutter-toolkit doctor` and of the command with `--verbose`.
Remove private paths and names first.
