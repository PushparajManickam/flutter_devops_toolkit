import 'dart:convert';
import 'dart:io';

import '../core/project.dart';
import '../core/toolkit.dart';
import '../reporting/report.dart';

/// Used without an import: assets, native code, or tools run by name.
const _neverImported = {'cupertino_icons'};

/// Static dependency checks. They compare pubspec.yaml with import directives.
Check checkDependencies(Toolkit toolkit) {
  final project = toolkit.project;
  final ignored = toolkit.config.ignoredDependencies.toSet();
  final errors = <String>[];
  final warnings = <String>[];

  final libImports = <String>{};
  final allImports = <String>{};
  for (final directory in project.existingSourceDirectories) {
    // An example has its own pubspec.yaml.
    if (directory.startsWith('example/')) continue;
    for (final path in dartFiles(project.root, directory)) {
      final found = packageImports(File(toolkit.path(path)).readAsStringSync());
      allImports.addAll(found);
      if (directory == 'lib' || directory == 'bin') libImports.addAll(found);
    }
  }

  final declared = {
    project.name,
    ...project.dependencies.keys,
    ...project.devDependencies.keys,
  };
  for (final name in allImports.difference(declared).difference(ignored)) {
    errors.add('$name is imported but not declared in pubspec.yaml');
  }
  for (final name in libImports.difference(ignored)) {
    if (project.devDependencies.containsKey(name) &&
        !project.dependencies.containsKey(name)) {
      errors.add(
        '$name is imported from lib/ or bin/ but is only a '
        'dev_dependency',
      );
    }
  }

  // Packages can be used by configuration alone, such as lint rule sets.
  final settings = [
    for (final name in ['analysis_options.yaml', 'build.yaml', 'l10n.yaml'])
      if (File(toolkit.path(name)) case final f when f.existsSync())
        f.readAsStringSync(),
  ].join('\n');
  for (final MapEntry(key: name, :value) in project.dependencies.entries) {
    if (value == 'any') {
      warnings.add(
        '$name accepts any version; use a constraint such as ^1.0.0',
      );
    }
    if (value case {'git': final Object git}
        when git is! Map || git['ref'] == null) {
      warnings.add('$name follows a Git branch; add "ref" to pin it');
    }
    final fromSdk = value is Map && value.containsKey('sdk');
    if (!fromSdk &&
        !allImports.contains(name) &&
        !ignored.contains(name) &&
        !_neverImported.contains(name) &&
        !project.pubspec.containsKey(name) &&
        !settings.contains('package:$name/')) {
      warnings.add(
        '$name looks unused (no import found); if it is needed, '
        'add it to quality.ignore_dependencies',
      );
    }
  }
  if (project.type == ProjectType.app &&
      !File(toolkit.path('pubspec.lock')).existsSync()) {
    warnings.add(
      'pubspec.lock is missing; run "flutter pub get" and commit it',
    );
  }

  if (errors.isNotEmpty) {
    return Check(
      'dependencies',
      CheckStatus.failed,
      '${errors.length} problem(s)',
      [...errors, ...warnings],
    );
  }
  if (warnings.isNotEmpty) {
    return Check(
      'dependencies',
      CheckStatus.warning,
      '${warnings.length} suggestion(s)',
      warnings,
    );
  }
  return Check(
    'dependencies',
    CheckStatus.passed,
    '${project.dependencies.length} dependencies are consistent',
  );
}

final _skipped = RegExp(r'(?:\s|//[^\n]*|/\*.*?\*/|#![^\n]*)+', dotAll: true);
final _directive = RegExp(
  r'(?:@[\w.]+(?:\([^)]*\))?\s*)*(?:library|import|export|part)\b[^;]*;',
);
final _packageUri = RegExp(r"""['"]package:(\w+)/""");

/// Names of the packages that [source] imports or exports. Reads only the
/// directives at the top, so imports inside later strings do not count.
Set<String> packageImports(String source) {
  final names = <String>{};
  var position = 0;
  while (true) {
    position = _skipped.matchAsPrefix(source, position)?.end ?? position;
    final directive = _directive.matchAsPrefix(source, position);
    if (directive == null) return names;
    names.addAll(_packageUri.allMatches(directive[0]!).map((m) => m[1]!));
    position = directive.end;
  }
}

/// Lists newer versions. Never changes pubspec.yaml or pubspec.lock.
Future<Check> checkOutdated(Toolkit toolkit) async {
  if (toolkit.dryRun) {
    await toolkit.exec(toolkit.dart(['pub', 'outdated', '--json']));
    return Check('outdated', CheckStatus.skipped, 'dry run');
  }
  final output = await toolkit.query(
    toolkit.dart(['pub', 'outdated', '--json']),
  );
  final start = output.stdout.indexOf('{');
  if (!output.ok || start < 0) {
    return Check(
      'outdated',
      CheckStatus.warning,
      'could not ask pub for versions',
      [output.stderr.trim()],
    );
  }
  final details = outdatedPackages(output.stdout.substring(start));
  return details.isEmpty
      ? Check('outdated', CheckStatus.passed, 'all dependencies are current')
      : Check(
          'outdated',
          CheckStatus.warning,
          '${details.length} newer version(s); nothing was changed',
          details,
        );
}

/// Formats the direct dependencies in the output of `pub outdated --json`.
List<String> outdatedPackages(String json) {
  String version(Object? entry) =>
      entry is Map ? '${entry['version']}' : 'none';
  final data = jsonDecode(json) as Map<String, Object?>;
  return [
    for (final package
        in (data['packages'] as List).cast<Map<String, Object?>>())
      if (package['kind'] != 'transitive' &&
          version(package['current']) != version(package['latest']))
        '${package['package']}: ${version(package['current'])}, '
            'resolvable ${version(package['resolvable'])}, '
            'latest ${version(package['latest'])}'
            '${package['isDiscontinued'] == true ? ' (discontinued)' : ''}',
  ];
}
