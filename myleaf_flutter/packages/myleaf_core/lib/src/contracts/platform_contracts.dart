import '../models/compilation_record.dart';
import '../models/latex_document.dart';

/// Platform-agnostic LaTeX compiler contract.
/// - Desktop (macOS / Windows / Linux): `LocalLaTeXCompiler` via Tectonic / pdflatex
/// - Chromebook (Web) & future iOS / Android: `RemoteLaTeXCompiler` via HTTP API
abstract interface class LaTeXCompiler {
  Future<String?> detectEngineVersion();
  Future<CompilationResult> compile({
    required String source,
    String? documentPath,
    TextFileEncoding encoding = TextFileEncoding.utf8,
    String? bundleUrl,
  });
}

/// Platform-agnostic document exporter (PDF save / LaTeX -> DOCX).
abstract interface class DocumentExporter {
  Future<bool> isDocxExportAvailable();
  Future<void> exportDocx({
    required String source,
    required String destinationPath,
  });
}

/// Platform-agnostic secret storage (Keychain / Windows Credential Manager / Secure Storage).
abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

/// Platform-agnostic key-value preferences store.
abstract interface class KeyValueStore {
  Future<String?> getString(String key);
  Future<void> setString(String key, String? value);
  Future<bool?> getBool(String key);
  Future<void> setBool(String key, bool value);
  Future<List<String>> getStringList(String key);
  Future<void> setStringList(String key, List<String> value);
}

/// Platform-agnostic file dialog & external opener abstractions.
abstract interface class FileDialogService {
  Future<String?> pickOpenFile({required List<String> allowedExtensions});
  Future<String?> pickSaveFile({
    required List<String> allowedExtensions,
    required String suggestedName,
  });
}

abstract interface class ClipboardService {
  Future<void> copy(String text);
}

abstract interface class FileOpenerService {
  Future<void> reveal(String path);
  Future<void> open(String path);
}

/// Platform-aware directory paths so macOS upgrades continue reusing
/// `~/Library/Caches/Tectonic` and `~/Library/Application Support/myleaf`.
abstract interface class AppPaths {
  String get appSupportDir;
  String get managedBinDir;
  String get tectonicCacheDir;
  String get buildCacheDir;
  String get pdfCacheDir;
  String get logsDir;
}
