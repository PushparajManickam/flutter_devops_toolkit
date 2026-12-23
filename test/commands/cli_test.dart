import 'dart:convert';

import 'package:flutter_devops_toolkit/src/core/exceptions.dart';
import 'package:flutter_devops_toolkit/src/core/process_runner.dart';
import 'package:flutter_devops_toolkit/src/version.dart';
import 'package:test/test.dart';

import '../helpers.dart';

const app = {'pubspec.yaml': appPubspec, 'lib/main.dart': 'void main() {}'};

void main() {
  group('command line', () {
    test('--version and --help', () async {
      final root = project({});
      expect(
        (await cli(['--version'], root: root)).out,
        contains(packageVersion),
      );
      final help = await cli(['--help'], root: root);
      expect(help.code, 0);
      expect(help.out, contains('quality'));
    });

    test('mistakes give exit code 64 on stderr', () async {
      final root = project(app);
      for (final arguments in [
        ['nonsense'],
        ['build'],
        ['build', 'symbian'],
        ['test', 'everything'],
        ['quality', 'extra'],
        ['create', 'app'],
        ['create', 'app', 'Bad-Name'],
        ['create', 'app', 'fine', '--org', 'nodots'],
        ['release', 'prepare', '--bump', 'huge'],
        ['hooks', 'run', 'post-merge'],
        ['--project-dir', 'does/not/exist', 'quality'],
      ]) {
        final result = await cli(arguments, root: root);
        expect(result.code, ExitCodes.usage, reason: '$arguments');
        expect(result.err, isNotEmpty, reason: '$arguments');
      }
    });

    test('an invalid configuration gives exit code 78', () async {
      final root = project({...app, 'flutter_toolkit.yaml': 'tset: {}'});
      final result = await cli(['quality'], root: root);
      expect(result.code, ExitCodes.config);
      expect(result.err, contains('tset unknown key'));
      expect((await cli(['config', 'validate'], root: root)).code, 78);
    });

    test('a folder without pubspec.yaml gives exit code 78', () async {
      expect((await cli(['quality'], root: project({}))).code, 78);
    });

    test('--quiet prints nothing on success', () async {
      final result = await cli(['quality', '-q'], root: project(app));
      expect(result.out, isEmpty);
    });

    test('config init does not overwrite', () async {
      final root = project(app);
      expect((await cli(['config', 'init'], root: root)).code, 0);
      expect((await cli(['config', 'validate'], root: root)).code, 0);
      expect((await cli(['config', 'init'], root: root)).code, 1);
    });
  });

  group('doctor', () {
    test('a missing required tool fails, an optional one does not', () async {
      final root = project({});
      final optional = FakeProcessRunner(missing: {'fvm', 'gh', 'java'});
      expect((await cli(['doctor'], root: root, processes: optional)).code, 0);
      final required = FakeProcessRunner(missing: {'git'});
      expect((await cli(['doctor'], root: root, processes: required)).code, 1);
      expect(exists(root, '.toolkit'), isFalse);
    });

    test('reports a different Flutter version', () async {
      final root = project({
        ...app,
        'flutter_toolkit.yaml': 'flutter: {version: 3.35.3}',
      });
      final result = await cli(
        ['doctor'],
        root: root,
        processes: FakeProcessRunner(
          onRun: (c, _) => ProcessOutput(0, 'Flutter 3.29.0 stable'),
        ),
      );
      expect(result.code, 1);
      expect(result.err, contains('3.29.0 is active'));
    });
  });

  group('create', () {
    test('dry run changes nothing', () async {
      final root = project({});
      final processes = FakeProcessRunner();
      final result = await cli(
        ['create', 'app', 'my_app', '--dry-run'],
        root: root,
        processes: processes,
      );
      expect(result.code, 0);
      expect(result.out, contains('flutter create --template=app'));
      expect(exists(root, 'my_app'), isFalse);
      expect(processes.commands, isEmpty);
    });

    test('refuses a folder with content', () async {
      final root = project({'my_app/keep.txt': 'x'});
      final result = await cli(['create', 'app', 'my_app'], root: root);
      expect(result.code, 1);
      expect(read(root, 'my_app/keep.txt'), 'x');
    });

    test('adds the standard files and pins a Flutter version', () async {
      final root = project({});
      final processes = FakeProcessRunner(
        onRun: (command, directory) {
          if (command.contains('create')) {
            writeFiles(directory, {
              ...app,
              'test/widget_test.dart': '//',
              '.gitignore': '/build/\n',
            });
          }
          return command.contains('--show-toplevel')
              ? ProcessOutput(128, '')
              : null;
        },
      );
      final result = await cli(
        [
          'create', 'app', 'my_app', '-d', 'sub/dir', //
          '--platforms', 'web,android', '--flutter-version', '3.35.3',
        ],
        root: root,
        processes: processes,
      );
      expect(result.code, 0, reason: result.err);
      expect(
        processes.lines.first,
        startsWith('fvm spawn 3.35.3 create --template=app'),
      );
      expect(processes.lines.first, contains('--platforms=web,android'));
      expect(processes.lines, contains('git init --initial-branch=main'));
      expect(
        processes.lines,
        contains('fvm use 3.35.3 --force --skip-pub-get'),
      );
      expect(exists(root, 'sub/dir/lib/features/.gitkeep'), isTrue);
      expect(exists(root, 'sub/dir/test/widget/widget_test.dart'), isTrue);
      expect(
        read(root, 'sub/dir/flutter_toolkit.yaml'),
        contains('\n  version: 3.35.3 '),
      );
      final ignore = read(root, 'sub/dir/.gitignore');
      expect(ignore, startsWith('/build/\n'));
      expect('build/'.allMatches(ignore), hasLength(1));
      expect(ignore, contains('key.properties'));
    });
  });

  test('setup keeps existing files and is repeatable', () async {
    final root = project({...app, 'README.md': 'mine', '.gitignore': 'x'});
    expect((await cli(['setup'], root: root)).code, 0);
    expect(read(root, 'README.md'), 'mine');
    expect(exists(root, 'flutter_toolkit.yaml'), isTrue);
    final ignore = read(root, '.gitignore');
    expect(ignore, startsWith('x\n'));
    expect((await cli(['setup'], root: root)).code, 0);
    expect(read(root, '.gitignore'), ignore);
  });

  group('quality', () {
    ProcessOutput? respond(List<String> command, String _) {
      if (command.contains('format')) {
        return ProcessOutput(
          0,
          'Changed lib/a.dart\nChanged lib/b.g.dart\nFormatted 2 files',
        );
      }
      if (command.contains('analyze')) {
        return ProcessOutput(1, '  error • Bad thing • lib/a.dart:1:1 • bad');
      }
      return null;
    }

    test('reports problems and ignores generated files', () async {
      final root = project(app);
      final result = await cli(
        ['quality'],
        root: root,
        processes: FakeProcessRunner(onRun: respond),
      );
      expect(result.code, 1);
      final report =
          jsonDecode(read(root, '.toolkit/reports/quality.json')) as Map;
      final checks = {
        for (final Map<String, Object?> c in (report['checks'] as List).cast())
          c['name']: c,
      };
      expect(checks['format']!['details'], ['lib/a.dart']);
      expect(checks['analyze']!['status'], 'failed');
      expect(read(root, '.toolkit/.gitignore'), '*\n');
    });

    test('--fix never touches dependencies', () async {
      final processes = FakeProcessRunner();
      await cli(['quality', '--fix'], root: project(app), processes: processes);
      expect(processes.lines, contains('dart fix --apply'));
      expect(processes.lines.where((l) => l.contains('upgrade')), isEmpty);
    });

    test('uses FVM in a pinned project', () async {
      final processes = FakeProcessRunner();
      await cli(
        ['analyze'],
        root: project({...app, '.fvmrc': '{}'}),
        processes: processes,
      );
      expect(processes.lines.single, startsWith('fvm flutter analyze'));
    });
  });

  group('test', () {
    FakeProcessRunner tests({int hits = 1, bool pass = true}) =>
        FakeProcessRunner(
          onRun: (_, directory) {
            writeFiles(directory, {
              '.toolkit/reports/test-events.json':
                  '{"type":"testDone","testID":1,"result":'
                  '"${pass ? 'success' : 'failure'}","skipped":false,'
                  '"hidden":false}',
              'coverage/lcov.info':
                  'SF:lib/main.dart\nDA:1,$hits\nDA:2,0\nend_of_record\n',
            });
            return ProcessOutput(pass ? 0 : 1, '');
          },
        );
    const files = {
      ...app,
      'test/unit/a_test.dart': '',
      'test/widget/b_test.dart': '',
      'flutter_toolkit.yaml': 'coverage: {minimum: 50}',
    };

    test('runs one kind', () async {
      final processes = tests();
      final result = await cli(
        ['test', 'widget'],
        root: project(files),
        processes: processes,
      );
      expect(result.code, 0);
      expect(processes.lines.single, endsWith(' test/widget'));
    });

    test('checks the coverage threshold', () async {
      final root = project(files);
      Future<int> run(int hits) async => (await cli(
        ['test', '--coverage'],
        root: root,
        processes: tests(hits: hits),
      )).code;
      expect(await run(1), 0);
      expect(await run(0), 1);
    });

    test('fails when a test fails or none exist', () async {
      final failing = tests(pass: false);
      expect(
        (await cli(['test'], root: project(files), processes: failing)).code,
        1,
      );
      expect((await cli(['test'], root: project(app))).code, 1);
      expect(
        (await cli(['test', 'integration'], root: project(files))).code,
        1,
      );
    });

    test('a crash before the first test is not a success', () async {
      expect((await cli(['test'], root: project(files))).code, 1);
    });
  });

  group('build', () {
    const flavored = {
      ...app,
      'env/dev.json': '{}',
      'flutter_toolkit.yaml':
          'build: {flavors: [dev], environments: {dev: env/dev.json}}',
    };

    test('passes options on and collects the output', () async {
      final root = project(flavored);
      final processes = FakeProcessRunner(
        onRun: (_, directory) {
          writeFiles(directory, {
            'build/app/outputs/flutter-apk/app-dev-profile.apk': 'apk',
            'build/app/outputs/flutter-apk/app-release.apk': 'stale',
          });
          return null;
        },
      );
      final result = await cli(
        [
          'build', 'android-apk', '--mode', 'profile', '--flavor', 'dev', //
          '--env', 'dev', '--dart-define', 'TOKEN=secret', '--', '--no-pub',
        ],
        root: root,
        processes: processes,
      );
      expect(result.code, 0, reason: result.err);
      expect(
        processes.lines.single,
        'flutter build apk --profile --flavor=dev '
        '--dart-define-from-file=env/dev.json --dart-define=TOKEN=secret '
        '--no-pub',
      );
      expect(result.out, isNot(contains('secret')));
      const output = 'dist/1.2.3+4/android-apk-dev-profile';
      expect(read(root, '$output/app-dev-profile.apk'), 'apk');
      expect(exists(root, '$output/app-release.apk'), isFalse);
    });

    test('refuses impossible builds', () async {
      final root = project(flavored);
      Future<int> build(List<String> arguments) async => (await cli(
        ['build', ...arguments],
        root: root,
        operatingSystem: 'windows',
      )).code;
      expect(await build(['ios']), ExitCodes.unavailable);
      expect(await build(['linux']), ExitCodes.unavailable);
      expect(await build(['web', '--flavor', 'dev']), ExitCodes.usage);
      expect(await build(['android-apk', '--flavor', 'x']), ExitCodes.usage);
      expect(await build(['web', '--env', 'x']), ExitCodes.usage);
      expect(await build(['all']), ExitCodes.config);
    });

    test('success without an output file is a failure', () async {
      final result = await cli(['build', 'web'], root: project(app));
      expect(result.code, 1);
      expect(result.err, contains('no output was found'));
    });

    test('a failed build gives a hint and a log', () async {
      final result = await cli(
        ['build', 'android-apk'],
        root: project(app),
        processes: FakeProcessRunner(
          onRun: (_, _) => ProcessOutput(1, '[!] No Android SDK found.'),
        ),
      );
      expect(result.code, 1);
      expect(result.err, contains('ANDROID_HOME'));
      expect(result.err, contains('.toolkit/logs/build-android-apk'));
    });
  });
}
