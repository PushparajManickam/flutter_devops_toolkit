import 'dart:io';

import 'package:args/args.dart';
import 'package:flutter_devops_toolkit/flutter_devops_toolkit.dart';
import 'package:flutter_devops_toolkit/src/automation/templates.dart';
import 'package:flutter_devops_toolkit/src/configuration/config.dart';
import 'package:flutter_devops_toolkit/src/core/project.dart';
import 'package:test/test.dart';

/// Keeps the documentation in line with the program.
void main() {
  final documents = [
    File('README.md'),
    ...Directory('docs').listSync().whereType<File>(),
  ];

  test('documented commands and options exist', () {
    final text = [
      for (final document in documents) document.readAsStringSync(),
      readme('demo', ProjectType.app, ''),
    ].join('\n').replaceAll('\r', '');
    final commands = RegExp(r'^\s*flutter-toolkit (.+)$', multiLine: true)
        .allMatches(text)
        .map((match) => match[1]!.split(RegExp(r'\s+#')).first.trim())
        .toSet();
    expect(commands.length, greaterThan(25));

    final runner = ToolkitRunner();
    for (final command in commands) {
      // Throws for an unknown option or value.
      final ArgResults results = runner.parse(command.split(' '));
      var parsed = results;
      var known = runner.commands;
      while (parsed.command != null) {
        parsed = parsed.command!;
        known = known[parsed.name]!.subcommands;
      }
      expect(parsed, isNot(same(results)), reason: command);
      expect(known, isEmpty, reason: '$command lacks a subcommand');
    }
  });

  test('documented configurations are valid', () {
    final blocks = [
      for (final document in documents)
        for (final match in RegExp(
          r'```yaml\n(.*?)```',
          dotAll: true,
        ).allMatches(document.readAsStringSync().replaceAll('\r', '')))
          if (match[1]!.startsWith('flutter:')) match[1]!,
    ];
    expect(blocks, hasLength(2));
    blocks.forEach(ToolkitConfig.parse);
  });

  test('every configuration key is documented', () {
    final text = File('docs/configuration.md').readAsStringSync();
    var section = '';
    for (final line in starterConfig.split('\n')) {
      if (RegExp(r'^(\w+):').firstMatch(line) case final match?) {
        section = match[1]!;
      } else if (RegExp(r'^  (?:# )?(\w+):').firstMatch(line)
          case final match?) {
        expect(text, contains('`$section.${match[1]}`'));
      }
    }
  });
}
