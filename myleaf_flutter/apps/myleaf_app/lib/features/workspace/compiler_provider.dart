import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:myleaf_core/myleaf_core.dart';

import 'compiler_factory_web.dart'
    if (dart.library.io) 'compiler_factory_desktop.dart';

/// Shared global compiler instance (avoids multi-tab engine state drift).
final latexCompilerProvider = Provider<LaTeXCompiler>((ref) {
  return createPlatformCompiler();
});

final compilerEngineVersionProvider = FutureProvider<String?>((ref) async {
  return ref.watch(latexCompilerProvider).detectEngineVersion();
});
