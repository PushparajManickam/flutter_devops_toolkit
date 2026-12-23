# Security policy

## Supported versions

Only the latest version receives fixes.

## Report a vulnerability

Please do not open a public issue. Use
[private vulnerability reporting](https://github.com/PushparajManickam/flutter_devops_toolkit/security/advisories/new)
and include the version, your operating system and the steps to reproduce.

## How the toolkit handles your data

- It has no telemetry and makes no network requests itself. Flutter, Dart, FVM
  and Git, which it runs, do.
- It never reads signing keys. Android and iOS signing stays in your project's
  native configuration.
- Values of `--dart-define` are hidden in terminal output and reports. They are
  still readable in the built app, so never put secrets in them.
- On Windows, `flutter` and `dart` are batch files. Arguments with characters
  that `cmd.exe` would interpret are refused, not escaped.
- Generated workflows have read-only permissions. Only the job that drafts a
  release can write, and it uses the temporary GitHub token.
