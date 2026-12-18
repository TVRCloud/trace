import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the real fonts (Inter, Bricolage Grotesque, the Material and Lucide icon fonts) so a rendered picture reads
/// like the phone, not the test runner's boxes. Same set as `tool/shots/`. Call from `setUpAll`.
Future<void> loadRealFonts() async {
  Future<void> family(String name, List<String> paths) async {
    final loader = FontLoader(name);
    for (final f in paths) {
      loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await loader.load();
  }

  // `flutter test` sets FLUTTER_ROOT; otherwise the dart binary sits in <root>/bin/cache/dart-sdk/bin.
  final root =
      Platform.environment['FLUTTER_ROOT'] ?? File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  await family('MaterialIcons', ['$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  await family('packages/lucide_icons_flutter/Lucide', ['${_packageDir('lucide_icons_flutter')}/assets/lucide.ttf']);
  // The dock's selected glyphs are the heavier 600 stroke.
  await family('packages/lucide_icons_flutter/Lucide600', ['${_packageDir('lucide_icons_flutter')}/assets/build_font/LucideVariable-w600.ttf']);
  await family('Inter', [for (final f in ['Regular', 'Medium', 'SemiBold']) 'assets/fonts/Inter-$f.ttf']);
  await family('BricolageGrotesque', [for (final f in ['SemiBold']) 'assets/fonts/BricolageGrotesque-$f.ttf']);
  await family('BricolageGrotesqueDisplay', [
    for (final f in ['SemiBold']) 'assets/fonts/BricolageGrotesqueDisplay-$f.ttf',
  ]);
}

/// Where pub resolved [name] (from `.dart_tool/package_config.json`), so the icon font matches the locked version.
String _packageDir(String name) {
  final config = jsonDecode(File('.dart_tool/package_config.json').readAsStringSync()) as Map<String, dynamic>;
  final pkg = (config['packages'] as List).cast<Map<String, dynamic>>().firstWhere((p) => p['name'] == name);
  return Directory('.dart_tool').absolute.uri.resolve(pkg['rootUri'] as String).toFilePath();
}
