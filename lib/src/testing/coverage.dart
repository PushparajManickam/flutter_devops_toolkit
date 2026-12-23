import 'package:path/path.dart' as p;

/// Line coverage totals per file, read from an LCOV report.
class Coverage {
  Coverage(this.files);

  /// Paths become relative to [root]. Skips files whose path ends with one of
  /// [excludedSuffixes].
  factory Coverage.parse(
    String lcov, {
    String root = '.',
    List<String> excludedSuffixes = const [],
  }) {
    final files = <String, ({int hit, int found})>{};
    String? file;
    var hit = 0;
    var found = 0;
    for (final line in lcov.split('\n').map((l) => l.trim())) {
      if (line.startsWith('SF:')) {
        file = projectPath(line.substring(3), root);
        hit = found = 0;
      } else if (line.startsWith('DA:')) {
        found++;
        if (int.parse(line.split(',')[1]) > 0) hit++;
      } else if (line == 'end_of_record' && file != null) {
        if (!excludedSuffixes.any(file.endsWith)) {
          files[file] = (hit: hit, found: found);
        }
        file = null;
      }
    }
    return Coverage(files);
  }

  final Map<String, ({int hit, int found})> files;

  int get hit => files.values.fold(0, (sum, f) => sum + f.hit);
  int get found => files.values.fold(0, (sum, f) => sum + f.found);

  /// 0 when nothing was measured, so an empty report cannot pass a threshold.
  double get percent => found == 0 ? 0 : hit * 100 / found;

  Map<String, Object?> toJson() => {
    'percent': double.parse(percent.toStringAsFixed(2)),
    'linesHit': hit,
    'linesFound': found,
    'files': {
      for (final entry in files.entries)
        entry.key: {
          'linesHit': entry.value.hit,
          'linesFound': entry.value.found,
        },
    },
  };
}

/// [path] relative to [root] with forward slashes, so that reports are the
/// same on every computer.
String projectPath(String path, String root) => p.isAbsolute(path)
    ? p.relative(path, from: root).replaceAll(r'\', '/')
    : path.replaceAll(r'\', '/');
