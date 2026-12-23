# Installation

## Windows 11

1. Install [Git for Windows](https://git-scm.com/download/win). The hooks need
   the shell that comes with it.
2. Install the latest stable Flutter (3.50 or newer), either
   [directly](https://docs.flutter.dev/get-started/install/windows) or with
   [FVM](https://fvm.app): `fvm install stable`, then `fvm global stable`.
   `flutter` and `dart` must work in a new terminal.
3. Install the toolkit in PowerShell:

   ```powershell
   dart pub global activate --source git https://github.com/PushparajManickam/flutter_devops_toolkit.git
   ```

4. If Dart warns that its folder is not on your PATH, run this once and open a
   new terminal:

   ```powershell
   $bin = "$env:LOCALAPPDATA\Pub\Cache\bin"
   [Environment]::SetEnvironmentVariable('Path', [Environment]::GetEnvironmentVariable('Path', 'User') + ";$bin", 'User')
   ```

5. Check the result:

   ```powershell
   flutter-toolkit doctor
   ```

Extra requirements depend on what you build: Android Studio for Android; Visual
Studio with "Desktop development with C++" (which includes a Windows SDK) for
Windows apps.

## macOS and Linux

```sh
dart pub global activate --source git https://github.com/PushparajManickam/flutter_devops_toolkit.git
export PATH="$PATH:$HOME/.pub-cache/bin"   # Also add this to ~/.zshrc or ~/.bashrc
flutter-toolkit doctor
```

## With the install script

The script does the same, and tells you when PATH needs a change.

```powershell
git clone https://github.com/PushparajManickam/flutter_devops_toolkit.git
cd flutter_devops_toolkit
powershell -ExecutionPolicy Bypass -File scripts\windows\install.ps1
```

```sh
git clone https://github.com/PushparajManickam/flutter_devops_toolkit.git
cd flutter_devops_toolkit
sh scripts/unix/install.sh
```

## A fixed version

Add `--git-ref <tag or commit>` to the `activate` command. Teams and CI should do
this, so that everybody runs the same code.

## Standalone executable

```sh
dart pub get
dart compile exe bin/flutter_toolkit.dart -o flutter-toolkit
```

Name it `flutter-toolkit.exe` on Windows. It starts faster and needs no pub cache.

## Update and uninstall

Run the `activate` command again to update. To uninstall, first run
`flutter-toolkit hooks uninstall` in projects that use the hooks, then:

```sh
dart pub global deactivate flutter_devops_toolkit
```
