# Architecture

The toolkit is a Dart package with one executable. Commands read options, services
do the work, and one class starts other programs.

```text
bin/flutter_toolkit.dart     Starts the runner and sets the exit code
lib/src/
  cli.dart                   Global options, command tree, error handling
  commands/                  One class per command: options in, exit code out
  core/                      Toolkit context, processes, logging, project, doctor
  configuration/             flutter_toolkit.yaml: reading and validation
  automation/                Project creation, CI workflows, templates
  quality/                   Structure, dependencies, format, analysis
  testing/                   Test runs, results, coverage
  building/                  Targets, build commands, output collection
  release/                   Versions, changelog, tags
  git/                       Repository queries, hooks, naming rules
  reporting/                 Report model and its JSON and Markdown output
```

## Rules

- **Commands stay thin.** Anything worth testing belongs in a service.
- **`Toolkit` is the context.** It has the project folder, configuration, logger and
  process runner. Services get it in their constructor; there is no global state.
- **All programs run through `ProcessRunner`.** Tests replace it with a fake.
  `Toolkit.exec` respects `--dry-run`; `Toolkit.query` is for commands that only read.
  File changes in a project go through `Toolkit.write` for the same reason.
- **Expected failures are `ToolkitException`s** with an exit code. Any other
  exception is a bug and exits with 70.
- **Checks return `Check` objects**, so the terminal, JSON and Markdown agree.
- **Child processes get no input.** A question would block CI and hooks forever.

## Decisions

- **Templates are Dart strings,** not files. Compiled executables cannot read package
  files, and pub does not tell a globally installed tool where they are.
- **Test results come from the JSON reporter,** not from the text output, whose
  format may change.
- **On Windows, risky arguments are refused.** Batch files parse their arguments a
  second time, and escaping for that is not reliable.
- **Four dependencies,** all from the Dart team: `args`, `path`, `pub_semver`, `yaml`.

## Add a build target

Add a value to `BuildTarget`, its output to `BuildService.findArtifacts` and its
runner to `ci_templates.dart`. The compiler points to the last two. The command,
help and configuration follow from the enum.

## Tests

| Folder | Contents |
| --- | --- |
| `test/unit/` | Parsing, rules and templates without processes |
| `test/commands/` | Whole commands in memory with a fake `ProcessRunner` |
| `test/integration/` | The real program, real Git repositories and hooks |

CI also installs the command and uses it on new Flutter projects.
