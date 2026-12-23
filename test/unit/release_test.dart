import 'package:flutter_devops_toolkit/src/configuration/config.dart';
import 'package:flutter_devops_toolkit/src/core/exceptions.dart';
import 'package:flutter_devops_toolkit/src/git/git.dart';
import 'package:flutter_devops_toolkit/src/git/git_rules.dart';
import 'package:flutter_devops_toolkit/src/release/changelog.dart';
import 'package:flutter_devops_toolkit/src/release/release_service.dart';
import 'package:test/test.dart';

void main() {
  test('bump', () {
    String bumped(String version, Bump part) =>
        '${ReleaseService.bump(ReleaseService.parseVersion(version), part)}';
    expect(bumped('1.2.3+4', Bump.major), '2.0.0+5');
    expect(bumped('1.2.3+4', Bump.minor), '1.3.0+5');
    expect(bumped('1.2.3', Bump.patch), '1.2.4');
    expect(bumped('1.2.3-beta.1+4', Bump.patch), '1.2.3+5');
    expect(bumped('1.2.3-beta.1+4', Bump.build), '1.2.3-beta.1+5');
    expect(bumped('1.2.3', Bump.build), '1.2.3+1');
  });

  test('invalid versions are refused', () {
    for (final text in [null, '', '1.2', 'one']) {
      expect(
        () => ReleaseService.parseVersion(text),
        throwsA(isA<ToolkitException>()),
      );
    }
  });

  test('replaceVersion keeps comments and nested versions', () {
    expect(
      ReleaseService.replaceVersion(
        'name: a\nversion: 1.0.0+1 # note\nx:\n  version: 1.0.0\n',
        '1.1.0+2',
      ),
      'name: a\nversion: 1.1.0+2 # note\nx:\n  version: 1.0.0\n',
    );
  });

  test('describeCommits groups by type', () {
    expect(
      describeCommits([
        Commit('1', 'feat(login): add passkeys'),
        Commit('2', 'fix!: drop old API'),
        Commit('3', 'chore: tidy'),
        Commit('4', 'Merge branch x'),
        Commit('5', 'Something else'),
      ]),
      '### Breaking changes\n\n- drop old API (2)\n\n'
      '### Added\n\n- **login:** add passkeys (1)\n\n'
      '### Other\n\n- Something else (5)',
    );
  });

  group('changelog', () {
    const old = '# Changelog\n\nIntro.\n\n## 1.0.0 - 2025-01-01\n\nFirst.\n';

    test('adds a section above older ones', () {
      final result = addChangelogSection(
        old,
        version: '1.1.0',
        date: '2026-01-01',
        body: 'New.',
      );
      expect(
        result,
        '# Changelog\n\nIntro.\n\n## 1.1.0 - 2026-01-01\n\nNew.\n\n'
        '## 1.0.0 - 2025-01-01\n\nFirst.\n',
      );
      expect(changelogSection(result, '1.1.0'), 'New.');
      expect(changelogSection(result, '1.0.0'), 'First.');
      expect(changelogSection(result, '1.1'), isNull);
    });

    test('moves unreleased text into the new section', () {
      final result = addChangelogSection(
        '# Changelog\n\n## [Unreleased]\n\n- By hand\n\n## [1.0.0]\n\nFirst.\n',
        version: '1.1.0',
        date: 'today',
        body: '- Generated',
      );
      expect(changelogSection(result, 'Unreleased'), isEmpty);
      expect(changelogSection(result, '1.1.0'), '- By hand\n\n- Generated');
      expect(changelogSection(result, '1.0.0'), 'First.');
    });

    test('starts a new file', () {
      expect(
        addChangelogSection('', version: '1.0.0', date: 'd', body: 'x'),
        '# Changelog\n\n## 1.0.0 - d\n\nx\n',
      );
    });
  });

  test('commit messages', () {
    final config = ToolkitConfig.parse('');
    for (final good in [
      'feat: add x',
      'fix(auth)!: y',
      '# comment\n\ndocs: z',
      'Merge branch "a"',
      'fixup! feat: x',
    ]) {
      expect(commitMessageProblem(good, config), isNull, reason: good);
    }
    for (final bad in [
      '',
      '# only a comment',
      'added stuff',
      'feat:no space',
    ]) {
      expect(commitMessageProblem(bad, config), isNotNull, reason: bad);
    }
  });

  test('branch names', () {
    final config = ToolkitConfig.parse('');
    expect(branchNameProblem('main', config), isNull);
    expect(branchNameProblem('feature/PROJ-1_x', config), isNull);
    expect(branchNameProblem('my-stuff', config), isNotNull);
    expect(branchNameProblem('feature/', config), isNotNull);
  });
}
