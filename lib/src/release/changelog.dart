import '../git/git.dart';

const _groups = {
  'feat': 'Added',
  'fix': 'Fixed',
  'perf': 'Performance',
  'refactor': 'Changed',
  'revert': 'Reverted',
  'docs': 'Documentation',
};

/// Groups [commits] by their conventional type as Markdown. Housekeeping types
/// such as `chore` and `ci` are left out; unknown messages go under "Other".
String describeCommits(List<Commit> commits) {
  final sections = <String, List<String>>{};
  final pattern = RegExp(r'^(\w+)(?:\(([^)]*)\))?(!)?: (.+)$');
  for (final commit in commits) {
    if (commit.subject.startsWith('Merge ')) continue;
    final match = pattern.firstMatch(commit.subject);
    final scope = match?[2] == null ? '' : '**${match![2]}:** ';
    final entry = '- $scope${match?[4] ?? commit.subject} (${commit.hash})';
    if (match?[3] != null || commit.message.contains('BREAKING CHANGE')) {
      (sections['Breaking changes'] ??= []).add(entry);
    } else if (match == null) {
      (sections['Other'] ??= []).add(entry);
    } else if (_groups[match[1]] case final group?) {
      (sections[group] ??= []).add(entry);
    }
  }
  return [
    for (final title in ['Breaking changes', ..._groups.values, 'Other'])
      if (sections[title] case final entries?)
        '### $title\n\n${entries.join('\n')}',
  ].join('\n\n');
}

final _heading = RegExp(r'^## +\[?([^\]\s]+)\]?.*$', multiLine: true);

/// The text below the heading of [version], or null without such a heading.
String? changelogSection(String changelog, String version) {
  final headings = _heading.allMatches(changelog).toList();
  for (final (index, heading) in headings.indexed) {
    if (heading[1] == version) {
      final end = index + 1 < headings.length
          ? headings[index + 1].start
          : changelog.length;
      return changelog.substring(heading.end, end).trim();
    }
  }
  return null;
}

/// Adds a section for [version] above the older ones. Text under "Unreleased"
/// moves into it, in front of the generated [body].
String addChangelogSection(
  String changelog, {
  required String version,
  required String date,
  required String body,
}) {
  final source = changelog.trim().isEmpty ? '# Changelog\n' : changelog;
  final unreleased = _heading
      .allMatches(source)
      .where((m) => m[1]!.toLowerCase() == 'unreleased')
      .firstOrNull;
  final pending = unreleased == null
      ? ''
      : changelogSection(source, unreleased[1]!)!;
  final text = [
    if (pending.isNotEmpty) pending,
    if (body.isNotEmpty) body,
  ].join('\n\n');
  final section =
      '## $version - $date\n\n${text.isEmpty ? 'No user-facing changes.' : text}';

  final int start;
  final int end;
  final older = _heading.allMatches(source).where((m) => m != unreleased);
  if (unreleased != null) {
    start = unreleased.end;
    end =
        older.where((m) => m.start > start).firstOrNull?.start ?? source.length;
  } else {
    start = end = older.firstOrNull?.start ?? source.length;
  }
  final before = source.substring(0, start).trimRight();
  final after = source.substring(end).trim();
  return '$before\n\n$section\n${after.isEmpty ? '' : '\n$after\n'}';
}
