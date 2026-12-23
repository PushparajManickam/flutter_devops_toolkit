/// A platform the toolkit can build for.
enum BuildTarget {
  androidApk('android-apk', 'apk', 'Android APK', flavors: true),
  androidAab('android-aab', 'appbundle', 'Android App Bundle', flavors: true),
  ios(
    'ios',
    'ios',
    'iOS app, unsigned by default',
    host: 'macos',
    flavors: true,
  ),
  web('web', 'web', 'web app'),
  windows('windows', 'windows', 'Windows desktop app', host: 'windows'),
  linux('linux', 'linux', 'Linux desktop app', host: 'linux'),
  macos('macos', 'macos', 'macOS desktop app', host: 'macos', flavors: true);

  const BuildTarget(
    this.id,
    this.flutterName,
    this.description, {
    this.host,
    this.flavors = false,
  });

  /// Name on the command line and in the configuration.
  final String id;

  /// Name of the `flutter build` subcommand.
  final String flutterName;
  final String description;

  /// The only operating system that can build this, or null for any.
  final String? host;
  final bool flavors;

  static final List<String> names = [for (final t in values) t.id];

  static BuildTarget byId(String id) => values.firstWhere((t) => t.id == id);
}
