import 'dart:io';

import 'package:path/path.dart' as p;

import '../configuration/config.dart';
import '../core/exceptions.dart';
import '../core/toolkit.dart';
import '../reporting/report.dart';
import 'build_target.dart';

class BuildOptions {
  BuildOptions({
    this.mode,
    this.flavor,
    this.environment,
    this.entrypoint,
    this.buildName,
    this.buildNumber,
    this.defines = const [],
    this.codesign = false,
    this.extra = const [],
  });

  final BuildMode? mode;
  final String? flavor;

  /// Key of `build.environments` in the configuration.
  final String? environment;
  final String? entrypoint;
  final String? buildName;
  final String? buildNumber;
  final List<String> defines;
  final bool codesign;

  /// Arguments passed to `flutter build` unchanged.
  final List<String> extra;
}

class BuildService {
  BuildService(this.toolkit);

  final Toolkit toolkit;

  Future<Report> run(List<BuildTarget> targets, BuildOptions options) async {
    final checks = <Check>[];
    final artifacts = <Map<String, Object?>>[];
    for (final target in targets) {
      checks.add(await _build(target, options, artifacts));
    }
    return Report(
      'Build report: ${toolkit.project.name}',
      checks,
      data: {'artifacts': artifacts},
    );
  }

  /// Throws when [target] cannot be built here with [options].
  void validate(BuildTarget target, BuildOptions options) {
    final config = toolkit.config;
    if (target.host != null && target.host != toolkit.operatingSystem) {
      throw ToolkitException(
        '${target.id} can only be built on ${target.host}; this computer runs '
        '${toolkit.operatingSystem}. Use a ${target.host} CI runner instead '
        '(see "flutter-toolkit ci init").',
        exitCode: ExitCodes.unavailable,
      );
    }
    final flavor = options.flavor;
    if (flavor != null) {
      if (!target.flavors) {
        throw ToolkitException(
          'Flutter has no flavors for ${target.id}; use --env instead.',
          exitCode: ExitCodes.usage,
        );
      }
      if (config.buildFlavors.isNotEmpty &&
          !config.buildFlavors.contains(flavor)) {
        throw ToolkitException(
          'Unknown flavor "$flavor". build.flavors has: '
          '${config.buildFlavors.join(', ')}.',
          exitCode: ExitCodes.usage,
        );
      }
      if (!RegExp(r'^\w+$').hasMatch(flavor)) {
        throw ToolkitException(
          'A flavor may only contain letters, digits and _, got "$flavor".',
          exitCode: ExitCodes.usage,
        );
      }
    }
    final environment = options.environment;
    if (environment != null) {
      final file = config.buildEnvironments[environment];
      if (file == null) {
        final known = config.buildEnvironments.keys.join(', ');
        throw ToolkitException(
          'Unknown environment "$environment". build.environments has: '
          '${known.isEmpty ? 'nothing yet' : known}.',
          exitCode: ExitCodes.usage,
        );
      }
      if (!File(toolkit.path(file)).existsSync()) {
        throw ToolkitException(
          'The file for environment "$environment" does not exist: $file',
          exitCode: ExitCodes.config,
        );
      }
    }
  }

  List<String> command(BuildTarget target, BuildOptions options) {
    final mode = options.mode ?? toolkit.config.buildMode;
    final file = toolkit.config.buildEnvironments[options.environment];
    return toolkit.flutter([
      'build',
      target.flutterName,
      '--${mode.name}',
      if (options.flavor != null) '--flavor=${options.flavor}',
      if (options.entrypoint != null) '--target=${options.entrypoint}',
      if (options.buildName != null) '--build-name=${options.buildName}',
      if (options.buildNumber != null) '--build-number=${options.buildNumber}',
      if (file != null) '--dart-define-from-file=$file',
      for (final define in options.defines) '--dart-define=$define',
      if (target == BuildTarget.ios && !options.codesign) '--no-codesign',
      ...options.extra,
    ]);
  }

  Future<Check> _build(
    BuildTarget target,
    BuildOptions options,
    List<Map<String, Object?>> artifacts,
  ) async {
    validate(target, options);
    final mode = options.mode ?? toolkit.config.buildMode;
    final log = StringBuffer();
    final watch = Stopwatch()..start();
    final output = await toolkit.exec(
      command(target, options),
      onLine: log.writeln,
    );
    if (output == null) return Check(target.id, CheckStatus.skipped, 'dry run');

    final stamp = DateTime.now().toIso8601String().replaceAll(
      RegExp(r'[:.]'),
      '-',
    );
    final logPath = '.toolkit/logs/build-${target.id}-$stamp.log';
    toolkit.outputDirectory('.toolkit/logs');
    toolkit.write(logPath, log.toString());

    if (!output.ok) {
      return Check(
        target.id,
        CheckStatus.failed,
        'flutter exited with code ${output.exitCode}; log: $logPath',
        [?hintFor(log.toString())],
      );
    }
    final found = findArtifacts(target, mode, options.flavor);
    if (found.isEmpty) {
      return Check(
        target.id,
        CheckStatus.failed,
        'flutter reported success but no output was found; log: $logPath',
      );
    }
    final version = (options.buildName ?? toolkit.project.version ?? 'unknown')
        .replaceAll(RegExp(r'[^\w.+-]'), '_');
    final folder = [target.id, ?options.flavor, mode.name].join('-');
    final destination = p.url.join(toolkit.config.buildOutput, version, folder);
    final directory = Directory(toolkit.path(destination));
    // Only this build's own folder is replaced, so no old file is left in it.
    if (directory.existsSync()) directory.deleteSync(recursive: true);
    toolkit.outputDirectory(destination);
    for (final entity in found) {
      final isBundle = entity is Directory && entity.path.endsWith('.app');
      copyEntity(
        entity,
        entity is File || isBundle
            ? p.join(directory.path, p.basename(entity.path))
            : directory.path,
      );
    }
    final size = _size(directory);
    artifacts.add({
      'target': target.id,
      'mode': mode.name,
      'flavor': options.flavor,
      'path': destination,
      'bytes': size,
      'seconds': watch.elapsed.inSeconds,
    });
    return Check(
      target.id,
      CheckStatus.passed,
      '$destination (${(size / 1e6).toStringAsFixed(1)} MB, '
      '${watch.elapsed.inSeconds}s)',
    );
  }

  /// Files or folders that `flutter build` creates for this exact variant.
  List<FileSystemEntity> findArtifacts(
    BuildTarget target,
    BuildMode mode,
    String? flavor,
  ) {
    final variant = [?flavor?.toLowerCase(), mode.name].join('-');
    final capitalized =
        '${mode.name[0].toUpperCase()}${mode.name.substring(1)}';
    final xcodeName = [capitalized, ?flavor].join('-');
    List<FileSystemEntity> matching(String directory, RegExp name) {
      final dir = Directory(toolkit.path(directory));
      if (!dir.existsSync()) return [];
      return [
        for (final entity in dir.listSync(followLinks: false))
          if (name.hasMatch(p.basename(entity.path))) entity,
      ];
    }

    List<FileSystemEntity> folder(List<String> candidates) => [
      for (final path in candidates)
        if (Directory(toolkit.path(path)) case final d when d.existsSync()) d,
    ];

    return switch (target) {
      BuildTarget.androidApk => matching(
        'build/app/outputs/flutter-apk',
        RegExp('^app(-(armeabi-v7a|arm64-v8a|x86_64))?-$variant\\.apk\$'),
      ),
      BuildTarget.androidAab => matching(
        'build/app/outputs/bundle/'
        '${flavor == null ? mode.name : '$flavor$capitalized'}',
        RegExp(r'\.aab$'),
      ),
      BuildTarget.ios => matching('build/ios/iphoneos', RegExp(r'\.app$')),
      BuildTarget.macos => matching(
        'build/macos/Build/Products/$xcodeName',
        RegExp(r'\.app$'),
      ),
      BuildTarget.web => folder(['build/web']),
      BuildTarget.windows => folder([
        for (final cpu in ['x64', 'arm64'])
          'build/windows/$cpu/runner/$capitalized',
      ]).take(1).toList(),
      BuildTarget.linux => folder([
        for (final cpu in ['x64', 'arm64'])
          'build/linux/$cpu/${mode.name}/bundle',
      ]).take(1).toList(),
    };
  }

  static int _size(Directory directory) => directory
      .listSync(recursive: true, followLinks: false)
      .whereType<File>()
      .fold(0, (sum, file) => sum + file.lengthSync());

  /// Advice for failures that are common and easy to misread.
  static String? hintFor(String log) {
    const hints = {
      'No Android SDK found':
          'Install Android Studio or set ANDROID_HOME, then run '
          '"flutter doctor".',
      'Unsupported class file major version':
          'The Java version does not match Gradle. Select a supported JDK '
          'with "flutter config --jdk-dir".',
      'Keystore file':
          'The signing keystore was not found. Check android/key.properties; '
          'never commit it.',
      'licenses have not been accepted':
          'Run "flutter doctor --android-licenses".',
      'Unable to find suitable Visual Studio toolchain':
          'Install Visual Studio with "Desktop development with C++".',
      'No CMAKE_CXX_COMPILER could be found':
          'The C++ compiler or the Windows SDK is missing. Run "flutter '
          'doctor" and add it in the Visual Studio Installer.',
      'INSTALL.vcxproj':
          'An earlier failed build may have left wrong CMake settings. Run '
          '"flutter clean" and build again.',
      'Building with plugins requires symlink support':
          'Enable Developer Mode in the Windows settings.',
      'CocoaPods not installed':
          'Install CocoaPods: https://guides.cocoapods.org',
      'is not configured to build on the web':
          'Run "flutter create . --platforms=web".',
      'project not configured':
          'Add the platform with "flutter create . --platforms=<name>".',
    };
    for (final MapEntry(:key, :value) in hints.entries) {
      if (log.toLowerCase().contains(key.toLowerCase())) return 'Hint: $value';
    }
    return null;
  }
}

/// Copies a file or directory tree. Links stay links, which macOS app bundles
/// need for a valid signature.
void copyEntity(FileSystemEntity source, String destination) {
  switch (source) {
    case Directory():
      Directory(destination).createSync(recursive: true);
      for (final child in source.listSync(followLinks: false)) {
        copyEntity(child, p.join(destination, p.basename(child.path)));
      }
    case Link():
      Link(destination).createSync(source.targetSync());
    case File():
      source.copySync(destination);
  }
}
