import 'dart:convert';

import '../core/logger.dart';
import '../core/toolkit.dart';

enum CheckStatus { passed, warning, failed, skipped }

class Check {
  Check(this.name, this.status, this.message, [this.details = const []]);

  final String name;
  final CheckStatus status;
  final String message;
  final List<String> details;

  Map<String, Object?> toJson() => {
    'name': name,
    'status': status.name,
    'message': message,
    'details': details,
  };
}

/// A list of checks, printed and saved as JSON and Markdown.
class Report {
  Report(this.title, this.checks, {this.data = const {}});

  final String title;
  final List<Check> checks;
  final Map<String, Object?> data;

  bool get passed => checks.every((c) => c.status != CheckStatus.failed);

  Map<String, Object?> toJson() => {
    'title': title,
    'passed': passed,
    'checks': [for (final check in checks) check.toJson()],
    ...data,
  };

  String toMarkdown() {
    final buffer = StringBuffer('# $title\n\n| Check | Status | Result |\n')
      ..writeln('| --- | --- | --- |');
    for (final c in checks) {
      final message = c.message.replaceAll('|', r'\|').replaceAll('\n', ' ');
      buffer.writeln('| ${c.name} | ${c.status.name} | $message |');
    }
    for (final c in checks.where((c) => c.details.isNotEmpty)) {
      buffer.writeln('\n## ${c.name}\n');
      for (final detail in c.details) {
        buffer.writeln('- ${detail.replaceAll('\n', '\n  ')}');
      }
    }
    return buffer.toString();
  }

  void print(Logger logger) {
    logger.heading(title);
    for (final check in checks) {
      final line = '${check.name}: ${check.message}';
      switch (check.status) {
        case CheckStatus.passed:
          logger.success(line);
        case CheckStatus.warning:
          logger.warn(line);
        case CheckStatus.failed:
          logger.error(line);
        case CheckStatus.skipped:
          logger.info('[skip] $line');
      }
      for (final detail in check.details) {
        final indented = '    ${detail.replaceAll('\n', '\n    ')}';
        check.status == CheckStatus.failed
            ? logger.errorDetail(indented)
            : logger.info(indented);
      }
    }
  }

  /// Prints the report and writes `.toolkit/reports/<fileName>.{json,md}`.
  void publish(Toolkit toolkit, String fileName) {
    print(toolkit.logger);
    if (toolkit.dryRun) return;
    toolkit.outputDirectory('.toolkit/reports');
    toolkit
      ..write(
        '.toolkit/reports/$fileName.json',
        '${const JsonEncoder.withIndent('  ').convert(toJson())}\n',
      )
      ..write('.toolkit/reports/$fileName.md', toMarkdown());
    toolkit.logger.info('Report: .toolkit/reports/$fileName.md (and .json)');
  }
}
