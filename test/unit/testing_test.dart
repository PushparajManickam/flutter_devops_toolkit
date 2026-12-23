import 'package:flutter_devops_toolkit/src/testing/coverage.dart';
import 'package:flutter_devops_toolkit/src/testing/test_results.dart';
import 'package:flutter_devops_toolkit/src/testing/test_service.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('coverage counts lines and skips excluded files', () {
    final coverage = Coverage.parse(
      'SF:lib\\a.dart\nDA:1,1\nDA:2,0\nend_of_record\n'
      'SF:lib/b.g.dart\nDA:1,0\nend_of_record\n',
      excludedSuffixes: ['.g.dart'],
    );
    expect(coverage.files.keys, ['lib/a.dart']);
    expect(coverage.percent, 50);
  });

  test('absolute paths become relative to the project', () {
    final root = p.absolute('demo');
    final file = p.join(root, 'lib', 'a.dart');
    expect(projectPath(file, root), 'lib/a.dart');
  });

  test('empty coverage is 0 percent', () {
    expect(Coverage.parse('').percent, 0);
  });

  test('test events become totals and failures', () {
    final results = TestResults()
      ..addEvents('''
{"type":"suite","suite":{"id":0,"path":"test/a_test.dart"}}
{"type":"testStart","test":{"id":1,"name":"loading","suiteID":0}}
{"type":"testDone","testID":1,"result":"success","skipped":false,"hidden":true}
{"type":"testStart","test":{"id":2,"name":"adds","suiteID":0}}
{"type":"testDone","testID":2,"result":"success","skipped":false,"hidden":false}
{"type":"testDone","testID":3,"result":"success","skipped":true,"hidden":false}
{"type":"testStart","test":{"id":4,"name":"breaks","suiteID":0}}
{"type":"error","testID":4,"error":"Expected: 1","stackTrace":"","isFailure":true}
{"type":"testDone","testID":4,"result":"failure","skipped":false,"hidden":false}
not json
''');
    expect(results.passed, 1);
    expect(results.skipped, 1);
    expect(results.failures.single.name, 'breaks');
    expect(results.failures.single.file, 'test/a_test.dart');
    expect(results.failures.single.error, 'Expected: 1');
  });

  test('tests are classified by folder, then by content', () {
    TestKind kind(String path, String source) =>
        TestService.kindOf(path, source);
    expect(kind('test/unit/a_test.dart', 'testWidgets('), TestKind.unit);
    expect(kind('test/widget/a_test.dart', 'test('), TestKind.widget);
    expect(kind('test/a_test.dart', "testWidgets('x'"), TestKind.widget);
    expect(kind('test/a_test.dart', "test('x'"), TestKind.unit);
  });

  test('collapse uses folders only when all their tests are selected', () {
    const all = [
      'test/a_test.dart',
      'test/u/b_test.dart',
      'test/u/c_test.dart',
    ];
    expect(TestService.collapse(all, all.toSet()), ['test']);
    expect(TestService.collapse(all, {all[1], all[2]}), ['test/u']);
    expect(TestService.collapse(all, {all[0], all[2]}), [
      'test/a_test.dart',
      'test/u/c_test.dart',
    ]);
    expect(TestService.collapse(all, {}), isEmpty);
  });
}
