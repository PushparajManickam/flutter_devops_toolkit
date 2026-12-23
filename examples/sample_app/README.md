# sample_app

Example app created with flutter-toolkit.

## Getting started

```sh
flutter pub get
flutter run
```

## Development

These commands need [flutter-toolkit](https://github.com/PushparajManickam/flutter_devops_toolkit).

```sh
flutter-toolkit quality          # Formatting, analysis and dependencies
flutter-toolkit test --coverage  # Tests with coverage
flutter-toolkit hooks install    # Run the checks on commit and push
```

## Structure

| Folder | Contents |
| --- | --- |
| `lib/core/` | App-wide code: configuration, networking, errors |
| `lib/features/` | One folder per feature |
| `lib/shared/` | Widgets and helpers used by several features |
| `test/unit/`, `test/widget/` | Tests by kind |
