import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';

import '../building/build_target.dart';
import '../core/exceptions.dart';
import '../core/project.dart';

enum FvmMode { auto, always, never }

enum Analyzer { auto, flutter, dart, both }

enum BuildMode { debug, profile, release }

const qualityCheckNames = [
  'structure',
  'dependencies',
  'format',
  'analyze',
  'outdated',
];
const preCommitChecks = ['branch', 'format', 'analyze'];
const prePushChecks = ['branch', 'test'];

/// Validated contents of `flutter_toolkit.yaml`. Every key is optional.
class ToolkitConfig {
  ToolkitConfig._(_Section root)
    : flutterVersion = root.section('flutter').version('version'),
      fvm = root.section('flutter').choice('fvm', FvmMode.values, FvmMode.auto),
      projectType = root
          .section('project')
          .optionalChoice('type', ProjectType.values),
      qualityChecks = root
          .section('quality')
          .strings('checks', qualityCheckNames, allowed: qualityCheckNames),
      requiredPaths = root.section('quality').strings('required_paths', []),
      generatedSuffixes = root.section('quality').strings(
        'generated_suffixes',
        ['.g.dart', '.freezed.dart', '.mocks.dart', '.gr.dart'],
      ),
      ignoredDependencies = root
          .section('quality')
          .strings('ignore_dependencies', []),
      analyzer = root
          .section('analysis')
          .choice('analyzer', Analyzer.values, Analyzer.auto),
      fatalInfos = root.section('analysis').boolean('fatal_infos', true),
      fatalWarnings = root.section('analysis').boolean('fatal_warnings', true),
      testIntegration = root.section('test').boolean('integration', false),
      integrationDirectory = root
          .section('test')
          .relativePath('integration_dir', 'integration_test'),
      testDevice = root.section('test').string('device'),
      coverageEnabled = root.section('coverage').boolean('enabled', false),
      coverageMinimum = root.section('coverage').percentage('minimum'),
      coverageExclude = root.section('coverage').strings('exclude', []),
      buildTargets = root
          .section('build')
          .strings('targets', [], allowed: BuildTarget.names),
      buildFlavors = root.section('build').strings('flavors', []),
      buildEnvironments = root.section('build').stringMap('environments'),
      buildMode = root
          .section('build')
          .choice('mode', BuildMode.values, BuildMode.release),
      buildOutput = root.section('build').relativePath('output_dir', 'dist'),
      tagPrefix = root.section('release').string('tag_prefix') ?? 'v',
      changelog = root
          .section('release')
          .relativePath('changelog', 'CHANGELOG.md'),
      preCommit = root.section('hooks').strings('pre_commit', [
        'format',
        'analyze',
      ], allowed: preCommitChecks),
      prePush = root
          .section('hooks')
          .strings('pre_push', prePushChecks, allowed: prePushChecks),
      checkCommitMessage = root
          .section('hooks')
          .boolean('commit_message', true),
      stagedOnly = root.section('hooks').boolean('staged_only', true),
      commitPattern = root
          .section('hooks')
          .regex('commit_pattern', defaultCommitPattern),
      branchPattern = root
          .section('hooks')
          .regex('branch_pattern', defaultBranchPattern),
      ciBranches = root.section('ci').strings('branches', ['main']),
      ciBuilds = root.section('ci').strings('builds', [
        'android-apk',
        'web',
      ], allowed: BuildTarget.names) {
    root.finish();
  }

  factory ToolkitConfig.parse(String source, {String name = fileName}) {
    final errors = <String>[];
    final Object? yaml;
    try {
      yaml = loadYaml(source);
    } on YamlException catch (e) {
      final line = e.span == null ? '' : ' line ${e.span!.start.line + 1}';
      throw _invalid(name, ['not valid YAML$line: ${e.message}']);
    }
    if (yaml != null && yaml is! YamlMap) {
      throw _invalid(name, ['the file must contain "key: value" sections']);
    }
    final config = ToolkitConfig._(_Section('', yaml as YamlMap?, errors));
    if (errors.isNotEmpty) throw _invalid(name, errors);
    return config;
  }

  factory ToolkitConfig.load(String path) {
    final file = File(path);
    return file.existsSync()
        ? ToolkitConfig.parse(file.readAsStringSync(), name: p.basename(path))
        : ToolkitConfig.parse('');
  }

  static ToolkitException _invalid(String name, List<String> errors) =>
      ToolkitException(
        'Invalid $name:\n${errors.map((e) => '  - $e').join('\n')}',
        exitCode: ExitCodes.config,
      );

  static const fileName = 'flutter_toolkit.yaml';

  static const defaultCommitPattern =
      r'^(build|chore|ci|docs|feat|fix|perf|refactor|revert|style|test)'
      r'(\([\w./-]+\))?!?: \S.*';
  static const defaultBranchPattern =
      r'^(main|master|develop|(feature|feat|bugfix|fix|hotfix|release|chore|'
      r'docs|refactor|test|ci|dependabot|renovate)/[\w./-]+)$';

  final String? flutterVersion;
  final FvmMode fvm;
  final ProjectType? projectType;
  final List<String> qualityChecks;
  final List<String> requiredPaths;
  final List<String> generatedSuffixes;
  final List<String> ignoredDependencies;
  final Analyzer analyzer;
  final bool fatalInfos;
  final bool fatalWarnings;
  final bool testIntegration;
  final String integrationDirectory;
  final String? testDevice;
  final bool coverageEnabled;
  final double coverageMinimum;
  final List<String> coverageExclude;
  final List<String> buildTargets;
  final List<String> buildFlavors;
  final Map<String, String> buildEnvironments;
  final BuildMode buildMode;
  final String buildOutput;
  final String tagPrefix;
  final String changelog;
  final List<String> preCommit;
  final List<String> prePush;
  final bool checkCommitMessage;
  final bool stagedOnly;
  final RegExp commitPattern;
  final RegExp branchPattern;
  final List<String> ciBranches;
  final List<String> ciBuilds;

  bool isGenerated(String path) => generatedSuffixes.any(path.endsWith);
}

/// Reads typed values from one YAML map and records every problem it finds.
class _Section {
  _Section(this._path, this._map, this._errors);

  final String _path;
  final YamlMap? _map;
  final List<String> _errors;
  final Map<String, _Section> _sections = {};
  final Set<String> _known = {};

  _Section section(String key) => _sections.putIfAbsent(key, () {
    final value = _read(key);
    if (value != null && value is! YamlMap) {
      _error(key, 'must be a section with indented keys');
    }
    return _Section(key, value is YamlMap ? value : null, _errors);
  });

  /// Reports keys that no reader asked for, which are usually typos.
  void finish() {
    for (final key in _map?.keys ?? const <Object?>[]) {
      if (!_known.contains(key)) {
        _error('$key', 'unknown key; expected one of ${_known.join(', ')}');
      }
    }
    for (final section in _sections.values) {
      section.finish();
    }
  }

  String? string(String key) {
    final value = _read(key);
    if (value == null) return null;
    if (value is String && value.trim().isNotEmpty) return value;
    _error(key, 'must be text, got "$value"');
    return null;
  }

  bool boolean(String key, bool fallback) {
    final value = _read(key);
    if (value == null) return fallback;
    if (value is bool) return value;
    _error(key, 'must be true or false, got "$value"');
    return fallback;
  }

  double percentage(String key) {
    final value = _read(key);
    if (value == null) return 0;
    if (value is num && value >= 0 && value <= 100) return value.toDouble();
    _error(key, 'must be a number from 0 to 100, got "$value"');
    return 0;
  }

  T choice<T extends Enum>(String key, List<T> values, T fallback) =>
      optionalChoice(key, values) ?? fallback;

  T? optionalChoice<T extends Enum>(String key, List<T> values) {
    final value = _read(key);
    if (value == null) return null;
    final match = values.where((v) => v.name == value).firstOrNull;
    if (match == null) {
      final allowed = values.map((v) => v.name).join(', ');
      _error(key, 'must be one of $allowed, got "$value"');
    }
    return match;
  }

  String? version(String key) {
    final value = _read(key);
    if (value == null) return null;
    try {
      return Version.parse(value.toString()).toString();
    } on FormatException {
      _error(key, 'must be a full version such as 3.50.4, got "$value"');
      return null;
    }
  }

  List<String> strings(
    String key,
    List<String> fallback, {
    List<String>? allowed,
  }) {
    final value = _read(key);
    if (value == null) return fallback;
    if (value is! YamlList || value.any((v) => v is! String)) {
      _error(key, 'must be a list of text values, such as [a, b]');
      return fallback;
    }
    final result = value.cast<String>().toList();
    for (final item in result) {
      if (allowed != null && !allowed.contains(item)) {
        _error(key, '"$item" is not one of ${allowed.join(', ')}');
      }
    }
    return result;
  }

  Map<String, String> stringMap(String key) {
    final value = _read(key);
    if (value == null) return {};
    if (value is! YamlMap || value.values.any((v) => v is! String)) {
      _error(key, 'must map names to file paths, such as dev: env/dev.json');
      return {};
    }
    return {for (final e in value.entries) '${e.key}': e.value as String};
  }

  /// A path inside the project. Output directories get replaced by builds, so
  /// anything that could point elsewhere is refused.
  String relativePath(String key, String fallback) {
    final value = string(key);
    if (value == null) return fallback;
    final normalized = p.url.normalize(value.replaceAll(r'\', '/'));
    if (normalized == '.' ||
        normalized.startsWith('..') ||
        p.posix.isAbsolute(normalized) ||
        p.windows.isAbsolute(value)) {
      _error(key, 'must be a path inside the project, got "$value"');
      return fallback;
    }
    return normalized;
  }

  RegExp regex(String key, String fallback) {
    final value = string(key) ?? fallback;
    try {
      return RegExp(value);
    } on FormatException catch (e) {
      _error(key, 'is not a valid regular expression: ${e.message}');
      return RegExp(fallback);
    }
  }

  Object? _read(String key) {
    _known.add(key);
    return _map?[key];
  }

  void _error(String key, String problem) {
    final node = _map?.nodes.entries
        .where((e) => (e.key as YamlNode).value.toString() == key)
        .map((e) => e.key as YamlNode)
        .firstOrNull;
    final line = node == null ? '' : 'line ${node.span.start.line + 1}: ';
    _errors.add('$line${_path.isEmpty ? '' : '$_path.'}$key $problem');
  }
}
