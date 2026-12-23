import 'dart:io';

import 'package:flutter_devops_toolkit/flutter_devops_toolkit.dart';

Future<void> main(List<String> args) async {
  exitCode = await ToolkitRunner().execute(args);
}
