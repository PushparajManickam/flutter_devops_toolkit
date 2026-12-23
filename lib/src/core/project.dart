import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'exceptions.dart';

enum ProjectType { app, package, plugin, dart }

/// Directories that can hold hand-written Dart code.
const sourceDirectories = [
  'bin',
  'lib',
  'test',
  'integration_test',
  'test_driver',
  'tool',
  'example/lib',
  'example/test',
  'example/integration_test',
];

/// A Dart or Flutter project, as described by its pubspec.yaml.
class Project {
  Project._(this.root, this.pubspec, this._configuredType);

  factory Project.load(String root, [ProjectType? type]) {
    final file = File(p.join(root, 'pubspec.yaml'));
    if (!file.existsSync()) {
      throw ToolkitException(
        'No pubspec.yaml in $root. Run this inside a Flutter project, '
        'or pass --project-dir.',
        exitCode: ExitCodes.config,
      );
    }
    final Object? yaml;
    try {
      yaml = loadYaml(file.readAsStringSync(), sourceUrl: file.uri);
    } on YamlException catch (e) {
      throw ToolkitException(
        'pubspec.yaml is not valid YAML: $e',
        exitCode: ExitCodes.config,
      );
    }
    if (yaml is! YamlMap || yaml['name'] is! String) {
      throw ToolkitException(
        'pubspec.yaml has no "name".',
        exitCode: ExitCodes.config,
      );
    }
    return Project._(root, yaml, type);
  }

  final String root;
  final YamlMap pubspec;
  final ProjectType? _configuredType;

  String get name => pubspec['name'] as String;
  String? get version => pubspec['version']?.toString();
  Map<String, Object?> get dependencies => _map('dependencies');
  Map<String, Object?> get devDependencies => _map('dev_dependencies');

  bool get isFlutter => dependencies.containsKey('flutter');

  late final ProjectType type = _configuredType ?? _detectType();

  ProjectType _detectType() {
    if (!isFlutter) return ProjectType.dart;
    if (pubspec['flutter'] case final YamlMap f when f.containsKey('plugin')) {
      return ProjectType.plugin;
    }
    return File(p.join(root, 'lib', 'main.dart')).existsSync()
        ? ProjectType.app
        : ProjectType.package;
  }

  List<String> get existingSourceDirectories => [
    for (final directory in sourceDirectories)
      if (Directory(p.join(root, directory)).existsSync()) directory,
  ];

  Map<String, Object?> _map(String key) => {
    if (pubspec[key] case final YamlMap map)
      for (final entry in map.entries) entry.key.toString(): entry.value,
  };
}

/// The `.dart` files below [directory], as sorted project-relative paths with
/// forward slashes.
List<String> dartFiles(String root, String directory) {
  final dir = Directory(p.join(root, directory));
  if (!dir.existsSync()) return [];
  return [
    for (final entity in dir.listSync(recursive: true, followLinks: false))
      if (entity is File && entity.path.endsWith('.dart'))
        p.split(p.relative(entity.path, from: root)).join('/'),
  ]..sort();
}
