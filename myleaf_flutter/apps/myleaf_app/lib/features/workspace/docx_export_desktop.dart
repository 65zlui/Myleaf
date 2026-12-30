import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:myleaf_core/myleaf_core.dart';

import '../settings/system_info_service.dart';

Future<Uint8List> convertTexToDocxImpl({
  required String source,
  required TextFileEncoding encoding,
  String? workingDirectory,
}) async {
  final pandoc = await SystemInfoService.detectPandoc();
  if (!pandoc.installed || pandoc.path == null) {
    throw StateError(
      'Pandoc is not installed. Install Pandoc (e.g. brew install pandoc) to export Word (.docx) documents.',
    );
  }

  final workDir = await Directory.systemTemp.createTemp('myleaf-docx-');
  final inputFile = File('${workDir.path}/input.tex');
  final outputFile = File('${workDir.path}/output.docx');

  try {
    final preflight = LaTeXPreflight.prepareForTectonic(source);
    if (encoding == TextFileEncoding.latin1) {
      await inputFile.writeAsBytes(latin1.encode(preflight.source), flush: true);
    } else {
      await inputFile.writeAsString(preflight.source, encoding: utf8, flush: true);
    }

    final result = await Process.run(
      pandoc.path!,
      [
        inputFile.path,
        '-o',
        outputFile.path,
        '--from=latex',
        '--to=docx',
      ],
      workingDirectory: (workingDirectory != null && workingDirectory.isNotEmpty)
          ? workingDirectory
          : workDir.path,
    ).timeout(const Duration(seconds: 60));

    if (result.exitCode != 0) {
      final stderr = (result.stderr as String).trim();
      throw StateError(
        stderr.isEmpty ? 'Pandoc exited with code ${result.exitCode}.' : stderr,
      );
    }
    if (!await outputFile.exists()) {
      throw StateError('Pandoc finished without producing a .docx file.');
    }
    return await outputFile.readAsBytes();
  } finally {
    try {
      if (await workDir.exists()) await workDir.delete(recursive: true);
    } catch (_) {}
  }
}
