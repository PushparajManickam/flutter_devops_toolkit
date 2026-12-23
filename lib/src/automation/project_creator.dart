import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';

import '../configuration/config.dart';
import '../core/exceptions.dart';
import '../core/project.dart';
import '../core/toolkit.dart';
import '../git/git.dart';
import 'templates.dart';

class CreateOptions {
  CreateOptions({
    required this.name,
    required this.type,
    this.organization = 'com.example',
    this.platforms = const [],
    this.description,
    this.flutterVersion,
    this.git = true,
    this.pub = true,
    this.doctor = false,
  });

  final String name;
  final ProjectType type;
  final String organization;
  final List<String> platforms;
  final String? description;

  /// SDK version to create the project with and pin through FVM.
  final String? flutterVersion;
  final bool git;
  final bool pub;
  final bool doctor;
}

const _reservedWords = {
  'abstract', 'as', 'assert', 'async', 'await', 'base', 'bool', 'break', //
  'case', 'catch', 'class', 'const', 'continue', 'covariant', 'dart',
  'default', 'deferred', 'do', 'double', 'dynamic', 'else', 'enum', 'export',
  'extends', 'extension', 'external', 'factory', 'false', 'final', 'finally',
  'flutter', 'flutter_test', 'for', 'function', 'get', 'hide', 'if',
  'implements', 'import', 'in', 'int', 'interface', 'is', 'late', 'library',
  'mixin', 'new', 'null', 'num', 'on', 'operator', 'part', 'required',
  'rethrow', 'return', 'sealed', 'set', 'show', 'static', 'super', 'switch',
  'sync', 'test', 'this', 'throw', 'true', 'try', 'typedef', 'var', 'void',
  'when', 'while', 'with', 'yield',
};

/// Returns why [name] cannot be a Dart package name, or null when it can.
String? projectNameProblem(String name) {
  if (!RegExp(r'^[a-z_][a-z0-9_]*$').hasMatch(name)) {
    final suggestion = name
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (m) => '${m[1]}_${m[2]}',
        )
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^[_0-9]+|_+$'), '');
    return '"$name" is not a valid Dart package name. Use lowercase letters, '
        'digits and underscores'
        '${suggestion.isEmpty ? '' : ', for example "$suggestion"'}.';
  }
  return _reservedWords.contains(name)
      ? '"$name" is reserved by Dart or Flutter. Choose another name.'
      : null;
}

class ProjectCreator {
  ProjectCreator(this.toolkit);

  /// Runs in the parent folder of the new project.
  final Toolkit toolkit;

  Future<void> create(CreateOptions options, String target) async {
    if (projectNameProblem(options.name) case final problem?) {
      throw ToolkitException(problem, exitCode: ExitCodes.usage);
    }
    if (!RegExp(
      r'^[a-zA-Z]\w*(\.[a-zA-Z]\w*)+$',
    ).hasMatch(options.organization)) {
      throw ToolkitException(
        '"${options.organization}" is not a valid organization. Use reverse '
        'domain notation, for example com.example.',
        exitCode: ExitCodes.usage,
      );
    }
    final version = options.flutterVersion;
    if (version != null) {
      try {
        Version.parse(version);
      } on FormatException {
        throw ToolkitException(
          '"$version" is not a full Flutter version such as 3.35.3.',
          exitCode: ExitCodes.usage,
        );
      }
    }
    final directory = Directory(target);
    if (FileSystemEntity.isFileSync(target) ||
        (directory.existsSync() && directory.listSync().isNotEmpty)) {
      throw ToolkitException('$target already exists and is not empty.');
    }
    if (!toolkit.dryRun) directory.createSync(recursive: true);

    final description =
        options.description ?? 'A new Flutter ${options.type.name}.';
    // Runs inside the target with "." so its path never reaches cmd.exe.
    final project = toolkit.dryRun ? toolkit : toolkit.at(p.absolute(target));
    final create = [
      'create',
      '--template=${options.type.name}',
      '--project-name=${options.name}',
      '--org=${options.organization}',
      '--description=$description',
      if (options.platforms.isNotEmpty)
        '--platforms=${options.platforms.join(',')}',
      '--no-pub',
      '.',
    ];
    if (toolkit.dryRun) toolkit.logger.info('[dry-run] mkdir $target');
    await project.execOrThrow(
      version == null
          ? project.flutter(create)
          : ['fvm', 'spawn', version, ...create],
    );
    if (toolkit.dryRun) {
      toolkit.logger.info(
        '[dry-run] add folders, README.md, .gitignore, '
        '${ToolkitConfig.fileName} and analysis options',
      );
      if (options.git) toolkit.logger.info('[dry-run] git init');
      if (options.pub) toolkit.logger.info('[dry-run] flutter pub get');
      return;
    }

    _addStructure(project, options.type);
    project.write('README.md', readme(options.name, options.type, description));
    project.write(
      ToolkitConfig.fileName,
      version == null
          ? starterConfig
          : starterConfig.replaceFirst(
              RegExp(r'# version: 3\.35\.3 *#'),
              'version: $version        #',
            ),
    );
    project.write(
      'analysis_options.yaml',
      analysisOptions(
        flutterLints: project.project.devDependencies.containsKey(
          'flutter_lints',
        ),
      ),
    );
    mergeGitignore(project);
    if (options.git) await _initializeGit(project);
    await _selectFlutterVersion(project);
    if (options.pub) {
      await project.execOrThrow(project.flutter(['pub', 'get']));
      // The templates of Flutter do not follow the stricter rules above.
      await project.execOrThrow(project.dart(['fix', '--apply']));
      await project.execOrThrow(
        project.dart(['format', ...project.project.existingSourceDirectories]),
      );
    }
    if (options.doctor) await project.exec(project.flutter(['doctor']));
    toolkit.logger
      ..success('Created ${options.type.name} ${options.name} in $target')
      ..info('Next: cd "$target" and run "flutter-toolkit quality"');
  }

  void _addStructure(Toolkit project, ProjectType type) {
    if (type != ProjectType.app) return;
    for (final folder in [
      'lib/core',
      'lib/features',
      'lib/shared',
      'test/unit',
    ]) {
      project.write('$folder/.gitkeep', '');
    }
    final generated = File(project.path('test/widget_test.dart'));
    if (generated.existsSync()) {
      Directory(project.path('test/widget')).createSync();
      generated.renameSync(project.path('test/widget/widget_test.dart'));
    }
  }

  /// Prepares an existing project. Adds missing files, never replaces one.
  Future<void> setup({
    bool git = true,
    bool pub = true,
    bool doctor = true,
  }) async {
    final project = toolkit.project;
    void addMissing(String path, String Function() contents) {
      if (File(toolkit.path(path)).existsSync()) {
        toolkit.logger.info('$path exists; left unchanged.');
      } else {
        toolkit.write(path, contents());
        if (!toolkit.dryRun) toolkit.logger.success('Created $path');
      }
    }

    addMissing(ToolkitConfig.fileName, () => starterConfig);
    addMissing(
      'analysis_options.yaml',
      () => analysisOptions(
        flutterLints: project.devDependencies.containsKey('flutter_lints'),
      ),
    );
    addMissing(
      'README.md',
      () => readme(
        project.name,
        project.type,
        '${project.pubspec['description'] ?? 'A Flutter project.'}'.trim(),
      ),
    );
    mergeGitignore(toolkit);
    if (git) await _initializeGit(toolkit);
    await _selectFlutterVersion(toolkit);
    if (pub) {
      await toolkit.execOrThrow(
        project.isFlutter
            ? toolkit.flutter(['pub', 'get'])
            : toolkit.dart(['pub', 'get']),
      );
    }
    if (doctor && project.isFlutter) {
      await toolkit.exec(toolkit.flutter(['doctor']));
    }
    toolkit.logger.success('Setup finished for ${project.name}');
  }

  /// Appends the standard entries that .gitignore does not have yet.
  static void mergeGitignore(Toolkit project) {
    final file = File(project.path('.gitignore'));
    final current = file.existsSync() ? file.readAsStringSync() : '';
    String normalize(String line) =>
        line.trim().replaceAll(RegExp(r'^/|/$'), '');
    final present = current.split('\n').map(normalize).toSet();
    final missing = gitignoreEntries
        .where((entry) => !present.contains(normalize(entry)))
        .toList();
    if (missing.every((entry) => entry.startsWith('#'))) return;
    final separator = current.isEmpty
        ? ''
        : current.endsWith('\n')
        ? '\n'
        : '\n\n';
    project.write(
      '.gitignore',
      '$current$separator# flutter-toolkit\n${missing.join('\n')}\n',
    );
  }

  Future<void> _initializeGit(Toolkit project) async {
    if (project.processes.which('git') == null) {
      project.logger.warn('git is not on PATH; skipped "git init".');
    } else if (await Git(project).root() != null) {
      project.logger.info('Already in a Git repository; skipped "git init".');
    } else {
      await project.execOrThrow(['git', 'init', '--initial-branch=main']);
    }
  }

  /// Pins the configured version with FVM. Without a configured version,
  /// nothing is downloaded or pinned.
  Future<void> _selectFlutterVersion(Toolkit project) async {
    final version = project.config.flutterVersion;
    if (version == null || project.config.fvm == FvmMode.never) return;
    if (project.processes.which('fvm') == null) {
      project.logger.warn(
        'flutter.version is $version but fvm is not on PATH, so the version '
        'was not selected. See https://fvm.app',
      );
      return;
    }
    await project.execOrThrow([
      'fvm',
      'use',
      version,
      '--force',
      '--skip-pub-get',
    ]);
  }
}
