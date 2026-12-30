import 'package:file_picker/file_picker.dart';
import 'package:myleaf_core/myleaf_core.dart';

import 'docx_export_web.dart'
    if (dart.library.io) 'docx_export_desktop.dart';
import 'tex_file_io_web.dart'
    if (dart.library.io) 'tex_file_io_desktop.dart';
import 'tex_file_service.dart';

/// Cross-platform `.tex` -> Word (`.docx`) export via local Pandoc on desktop.
class DocxExportService {
  static Future<SavedTexFile?> exportDocx({
    required String source,
    required String suggestedName,
    required TextFileEncoding encoding,
    String? documentPath,
  }) async {
    String? workDir;
    if (documentPath != null && documentPath.isNotEmpty) {
      final sep = documentPath.lastIndexOf(RegExp(r'[/\\]'));
      if (sep > 0) workDir = documentPath.substring(0, sep);
    }

    final bytes = await convertTexToDocxImpl(
      source: source,
      encoding: encoding,
      workingDirectory: workDir,
    );

    final base = suggestedName.toLowerCase().endsWith('.tex')
        ? suggestedName.substring(0, suggestedName.length - 4)
        : suggestedName;
    final fileName = base.toLowerCase().endsWith('.docx') ? base : '$base.docx';

    final uri = await FilePicker.saveFile(
      dialogTitle: 'Export Word Document',
      fileName: fileName,
      mimeType:
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      bytes: bytes,
    );
    if (uri == null) return null;

    final path = uri.scheme == 'file' ? uri.toFilePath() : null;
    final name = path != null ? fileNameFromPathOrUri(path) : fileName;
    return SavedTexFile(name: name, path: path);
  }
}
