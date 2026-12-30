import 'dart:io';

import 'package:myleaf_core/myleaf_core.dart';
import 'package:path/path.dart' as p;

/// Desktop filesystem layout preserving existing macOS native app caches
/// (`~/Library/Caches/Tectonic` and `~/Library/Application Support/myleaf`).
class DesktopPaths implements AppPaths {
  static const String _appName = 'myleaf';

  @override
  String get appSupportDir {
    if (Platform.isMacOS) {
      return p.join(_home, 'Library', 'Application Support', _appName);
    }
    if (Platform.isWindows) {
      final base = Platform.environment['LOCALAPPDATA'] ?? _home;
      return p.join(base, _appName);
    }
    final xdg = Platform.environment['XDG_DATA_HOME'];
    return (xdg != null && xdg.isNotEmpty)
        ? p.join(xdg, _appName)
        : p.join(_home, '.local', 'share', _appName);
  }

  @override
  String get managedBinDir => p.join(appSupportDir, 'bin');

  @override
  String get tectonicCacheDir {
    if (Platform.isMacOS) {
      return p.join(_home, 'Library', 'Caches', 'Tectonic');
    }
    if (Platform.isWindows) {
      final base = Platform.environment['LOCALAPPDATA'] ?? _home;
      return p.join(base, 'Tectonic', 'cache');
    }
    final xdg = Platform.environment['XDG_CACHE_HOME'];
    return (xdg != null && xdg.isNotEmpty)
        ? p.join(xdg, 'Tectonic')
        : p.join(_home, '.cache', 'Tectonic');
  }

  @override
  String get buildCacheDir => p.join(_cachesRoot, 'builds');

  @override
  String get pdfCacheDir => p.join(_cachesRoot, 'pdfs');

  @override
  String get logsDir {
    if (Platform.isMacOS) {
      return p.join(_home, 'Library', 'Logs', _appName);
    }
    if (Platform.isWindows) {
      return p.join(appSupportDir, 'logs');
    }
    final xdg = Platform.environment['XDG_STATE_HOME'];
    return (xdg != null && xdg.isNotEmpty)
        ? p.join(xdg, _appName, 'logs')
        : p.join(_home, '.local', 'state', _appName, 'logs');
  }

  String get _cachesRoot {
    if (Platform.isMacOS) {
      return p.join(_home, 'Library', 'Caches', _appName);
    }
    if (Platform.isWindows) {
      return p.join(appSupportDir, 'cache');
    }
    final xdg = Platform.environment['XDG_CACHE_HOME'];
    return (xdg != null && xdg.isNotEmpty)
        ? p.join(xdg, _appName)
        : p.join(_home, '.cache', _appName);
  }

  String get _home =>
      Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '.';
}
