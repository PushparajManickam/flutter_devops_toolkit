import 'dart:convert';

import 'package:flutter_devops_toolkit/src/core/logger.dart';
import 'package:flutter_devops_toolkit/src/core/toolkit.dart';
import 'package:flutter_devops_toolkit/src/quality/dependency_checker.dart';
import 'package:flutter_devops_toolkit/src/reporting/report.dart';
import 'package:test/test.dart';

import '../helpers.dart';

Check check(Map<String, String> files) => checkDependencies(
  Toolkit(
    root: project(files),
    logger: Logger(out: StringBuffer(), err: StringBuffer()),
    processes: FakeProcessRunner(),
  ),
);

void main() {
  test('packageImports reads imports, exports and conditional imports', () {
    expect(
      packageImports('''
#!/usr/bin/env dart
// Copyright; import 'package:x/x.dart';
/* import 'package:x/x.dart'; */
@TestOn('vm')
library;

import 'package:a/a.dart';
export "package:b/b.dart" show B;
import 'stub.dart'
    if (dart.library.io) 'package:c/c.dart';
// import 'package:x/x.dart';
import 'dart:io';

const template = """
import 'package:x/x.dart';
""";
'''),
      {'a', 'b', 'c'},
    );
  });

  test('finds undeclared, misplaced and unused dependencies', () {
    final result = check({
      'pubspec.yaml':
          'name: demo\ndependencies:\n  used: ^1.0.0\n  idle: ^1.0.0\n'
          '  loose: any\ndev_dependencies:\n  mocks: ^1.0.0\n',
      'lib/a.dart':
          "import 'package:used/a.dart';\nimport 'package:ghost/a.dart';\n"
          "import 'package:mocks/a.dart';\nimport 'package:loose/a.dart';\n"
          "import 'package:demo/b.dart';\n",
    });
    expect(result.status, CheckStatus.failed);
    final text = result.details.join('\n');
    expect(text, contains('ghost is imported but not declared'));
    expect(text, contains('mocks is imported from lib/'));
    expect(text, contains('idle looks unused'));
    expect(text, contains('loose accepts any version'));
    expect(text, isNot(contains('used is')));
  });

  test('ignored packages are not reported', () {
    final result = check({
      'pubspec.yaml': 'name: demo\ndependencies:\n  idle: ^1.0.0\n',
      'flutter_toolkit.yaml': 'quality: {ignore_dependencies: [idle]}',
    });
    expect(result.status, CheckStatus.passed);
  });

  test('outdatedPackages lists direct dependencies only', () {
    final json = jsonEncode({
      'packages': [
        {
          'package': 'a',
          'kind': 'direct',
          'isDiscontinued': true,
          'current': {'version': '1.0.0'},
          'resolvable': {'version': '1.1.0'},
          'latest': {'version': '2.0.0'},
        },
        {
          'package': 'b',
          'kind': 'transitive',
          'current': {'version': '1.0.0'},
          'latest': {'version': '2.0.0'},
        },
      ],
    });
    expect(outdatedPackages(json), [
      'a: 1.0.0, resolvable 1.1.0, latest 2.0.0 (discontinued)',
    ]);
  });
}
