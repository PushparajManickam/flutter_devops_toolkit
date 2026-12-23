import 'dart:io';

import 'package:path/path.dart' as p;

import '../building/build_target.dart';
import '../core/exceptions.dart';
import '../core/toolkit.dart';
import '../git/git.dart';
import 'ci_templates.dart';

/// Writes GitHub Actions workflows into the project's repository.
Future<void> initializeCi(
  Toolkit toolkit, {
  bool release = true,
  bool force = false,
}) async {
  if (!toolkit.project.isFlutter) {
    throw ToolkitException(
      'The generated workflows are for Flutter projects, and '
      '${toolkit.project.name} does not depend on Flutter.',
    );
  }
  final git = Git(toolkit);
  final root = await git.requireRoot();
  final directory = await git.projectPrefix();
  final config = toolkit.config;
  final files = {
    'flutter-ci.yml': ciWorkflow(
      CiOptions(
        type: toolkit.project.type,
        branches: config.ciBranches,
        builds: [for (final id in config.ciBuilds) BuildTarget.byId(id)],
        minimumCoverage: config.coverageMinimum,
        flutterVersion: config.flutterVersion,
        directory: directory,
      ),
    ),
    if (release)
      'flutter-release.yml': releaseWorkflow(
        tagPrefix: config.tagPrefix,
        directory: directory,
      ),
  };
  final repository = toolkit.at(root);
  final existing = [
    for (final name in files.keys)
      if (File(p.join(root, '.github', 'workflows', name)).existsSync()) name,
  ];
  if (existing.isNotEmpty && !force) {
    throw ToolkitException(
      '${existing.join(' and ')} already exist(s) in .github/workflows. '
      'Use --force to replace. Nothing was changed.',
    );
  }
  for (final MapEntry(:key, :value) in files.entries) {
    repository.write('.github/workflows/$key', value);
    if (!toolkit.dryRun) {
      toolkit.logger.success('Created .github/workflows/$key');
    }
  }
}
