import '../configuration/config.dart';

/// Returns what is wrong with a commit [message], or null when it is fine.
String? commitMessageProblem(String message, ToolkitConfig config) {
  final subject = message
      .split('\n')
      .map((line) => line.trim())
      .firstWhere((l) => l.isNotEmpty && !l.startsWith('#'), orElse: () => '');
  if (subject.isEmpty) return 'the commit message is empty';
  // Messages that Git writes itself.
  if (RegExp(
    r'^(Merge |Revert "|fixup! |squash! |amend! )',
  ).hasMatch(subject)) {
    return null;
  }
  if (config.commitPattern.hasMatch(subject)) return null;
  return '"$subject" does not match the required format, for example '
      '"feat(login): add biometric sign-in"';
}

/// Returns what is wrong with a [branch] name, or null when it is fine.
String? branchNameProblem(String branch, ToolkitConfig config) =>
    config.branchPattern.hasMatch(branch)
    ? null
    : '"$branch" does not match hooks.branch_pattern, for example '
          '"feature/biometric-login"';
