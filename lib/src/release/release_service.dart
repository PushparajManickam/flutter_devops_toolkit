import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';

import '../core/exceptions.dart';
import '../core/project.dart';
import '../core/toolkit.dart';
import '../git/git.dart';
import '../reporting/report.dart';
import 'changelog.dart';

enum Bump { major, minor, patch, build }

class ReleaseService {
  ReleaseService(this.toolkit) : _git = Git(toolkit);

  final Toolkit toolkit;
  final Git _git;

  Version get _version => parseVersion(toolkit.project.version);

  static Version parseVersion(String? text) {
    try {
      return Version.parse(text ?? '');
    } on FormatException {
      throw ToolkitException(
        '"${text ?? ''}" is not a valid version. Use major.minor.patch+build, '
        'for example 1.4.0+12.',
        exitCode: ExitCodes.config,
      );
    }
  }

  /// The version without its build number, as used in tags and the changelog.
  static String publicVersion(Version version) =>
      version.toString().split('+').first;

  static Version bump(Version v, Bump part) {
    final number = v.build.length == 1 && v.build.first is int
        ? v.build.first as int
        : null;
    final build = number == null ? null : '${number + 1}';
    return switch (part) {
      Bump.major => Version(v.major + 1, 0, 0, build: build),
      Bump.minor => Version(v.major, v.minor + 1, 0, build: build),
      // 1.2.3-beta becomes 1.2.3: the pre-release came before it.
      Bump.patch => Version(
        v.major,
        v.minor,
        v.isPreRelease ? v.patch : v.patch + 1,
        build: build,
      ),
      Bump.build => Version(
        v.major,
        v.minor,
        v.patch,
        pre: v.isPreRelease ? v.preRelease.join('.') : null,
        build: build ?? '1',
      ),
    };
  }

  String _tag(Version version) =>
      '${toolkit.config.tagPrefix}${publicVersion(version)}';

  /// The highest released version, ignoring tags that are not versions.
  Future<Version?> _latest() async {
    final prefix = toolkit.config.tagPrefix;
    Version? latest;
    for (final tag in await _git.tags(prefix)) {
      try {
        final version = Version.parse(tag.substring(prefix.length));
        if (latest == null || version > latest) latest = version;
      } on FormatException {
        continue;
      }
    }
    return latest;
  }

  String _readChangelog() {
    final file = File(toolkit.path(toolkit.config.changelog));
    return file.existsSync() ? file.readAsStringSync() : '';
  }

  Future<String> _describeNewCommits() async {
    if (!await _git.hasCommits()) return '';
    final latest = await _latest();
    return describeCommits(
      await _git.commits(
        latest == null ? 'HEAD' : '${_tag(latest)}..HEAD',
        projectOnly: true,
      ),
    );
  }

  /// Checks whether the current commit can be tagged as a release.
  Future<Report> validate() async {
    await _git.requireRoot();
    final version = _version;
    final name = publicVersion(version);
    final latest = await _latest();
    final changes = await _git.changes();
    final isApp = toolkit.project.type == ProjectType.app;
    final hasBuild = version.build.length == 1 && version.build.first is int;
    final notes = changelogSection(_readChangelog(), name);
    final artifacts = _artifacts(version);
    return Report('Release validation: ${_tag(version)}', [
      Check('version', CheckStatus.passed, '$version'),
      if (isApp)
        hasBuild
            ? Check(
                'build number',
                CheckStatus.passed,
                '${version.build.first}',
              )
            : Check(
                'build number',
                CheckStatus.failed,
                'app stores need one; use for example version: $name+1',
              ),
      latest == null || Version.parse(name) > latest
          ? Check(
              'order',
              CheckStatus.passed,
              latest == null ? 'first release' : 'newer than $latest',
            )
          : Check(
              'order',
              CheckStatus.failed,
              '$name is not newer than the released $latest',
            ),
      notes == null || notes.isEmpty
          ? Check(
              'changelog',
              CheckStatus.failed,
              '${toolkit.config.changelog} has no text for $name; '
                  'run "flutter-toolkit release prepare"',
            )
          : Check('changelog', CheckStatus.passed, 'has an entry for $name'),
      changes.isEmpty
          ? Check('working tree', CheckStatus.passed, 'clean')
          : Check(
              'working tree',
              CheckStatus.failed,
              '${changes.length} uncommitted change(s)',
              changes,
            ),
      artifacts.isEmpty
          ? Check('artifacts', CheckStatus.skipped, 'no builds of $version')
          : Check(
              'artifacts',
              CheckStatus.passed,
              '${artifacts.length} build(s)',
              artifacts,
            ),
    ]);
  }

  /// Updates the version and changelog and writes release notes. Commits,
  /// tags and uploads nothing.
  Future<void> prepare({Bump? part, String? newVersion}) async {
    await _git.requireRoot();
    final current = _version;
    final version = newVersion != null
        ? parseVersion(newVersion)
        : part != null
        ? bump(current, part)
        : current;
    final name = publicVersion(version);
    final latest = await _latest();
    if (latest != null && Version.parse(name) <= latest) {
      throw ToolkitException(
        '$name is not newer than the released $latest. '
        'Choose one with --bump or --set-version.',
      );
    }
    if (version != current) {
      final pubspec = File(toolkit.path('pubspec.yaml')).readAsStringSync();
      toolkit.write('pubspec.yaml', replaceVersion(pubspec, '$version'));
      toolkit.logger.success('version: $current -> $version');
    }
    var changelog = _readChangelog();
    if (changelogSection(changelog, name) == null) {
      changelog = addChangelogSection(
        changelog,
        version: name,
        date: DateTime.now().toIso8601String().substring(0, 10),
        body: await _describeNewCommits(),
      );
      toolkit.write(toolkit.config.changelog, changelog);
      toolkit.logger.success('${toolkit.config.changelog}: added $name');
    } else {
      toolkit.logger.info(
        '${toolkit.config.changelog} already describes $name; left unchanged.',
      );
    }
    final notes = _writeNotes(version, changelogSection(changelog, name)!);
    toolkit.logger
      ..heading('Next steps')
      ..info('1. Review pubspec.yaml, ${toolkit.config.changelog} and $notes')
      ..info('2. git add pubspec.yaml ${toolkit.config.changelog}')
      ..info('3. git commit -m "chore(release): $name"')
      ..info('4. flutter-toolkit release tag')
      ..info('5. git push origin ${_tag(version)}')
      ..info(
        '6. gh release create ${_tag(version)} --draft --notes-file $notes',
      );
  }

  Future<String> notes() async {
    final name = publicVersion(_version);
    final body =
        changelogSection(_readChangelog(), name) ?? await _describeNewCommits();
    final path = _writeNotes(_version, body);
    if (!toolkit.dryRun) toolkit.logger.success('Release notes: $path');
    return renderNotes(toolkit.project.name, name, body);
  }

  String _writeNotes(Version version, String body) {
    final path = p.url.join(
      toolkit.config.buildOutput,
      '$version',
      'RELEASE_NOTES.md',
    );
    if (!toolkit.dryRun) toolkit.outputDirectory(p.url.dirname(path));
    toolkit.write(
      path,
      renderNotes(toolkit.project.name, publicVersion(version), body),
    );
    return path;
  }

  static String renderNotes(String project, String version, String body) =>
      '''
# $project $version

<!-- Summarize this release in one or two sentences for your users. -->

## Changes

${body.isEmpty ? 'No user-facing changes.' : body}

## Upgrading

<!-- Describe required steps, or remove this section. -->
''';

  /// Creates an annotated tag after [validate] passes. Does not push it.
  Future<Report> tag() async {
    final report = await validate();
    if (!report.passed) return report;
    final tag = _tag(_version);
    await toolkit.execOrThrow([
      'git',
      'tag',
      '--annotate',
      tag,
      '--message=${toolkit.project.name} $tag',
    ]);
    if (!toolkit.dryRun) {
      toolkit.logger.success('Created $tag. Publish it: git push origin $tag');
    }
    return report;
  }

  List<String> _artifacts(Version version) {
    final base = p.url.join(toolkit.config.buildOutput, '$version');
    final directory = Directory(toolkit.path(base));
    if (!directory.existsSync()) return [];
    return [
      for (final entity in directory.listSync())
        if (entity is Directory) '$base/${p.basename(entity.path)}',
    ]..sort();
  }

  /// Changes only the version line, so comments and order survive.
  static String replaceVersion(String pubspec, String version) {
    final line = RegExp(r'^version:[^\S\n]*[^\s#]+', multiLine: true);
    if (!line.hasMatch(pubspec)) {
      throw ToolkitException(
        'pubspec.yaml has no "version:" line to update.',
        exitCode: ExitCodes.config,
      );
    }
    return pubspec.replaceFirst(line, 'version: $version');
  }
}
