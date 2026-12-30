import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:myleaf_core/myleaf_core.dart';

import 'tex_file_io_web.dart'
    if (dart.library.io) 'tex_file_io_desktop.dart';

class OpenedTexFile {
  final String name;
  final String? path;
  final String content;
  final TextFileEncoding encoding;

  const OpenedTexFile({
    required this.name,
    required this.path,
    required this.content,
    required this.encoding,
  });
}

class SavedTexFile {
  final String name;
  final String? path;

  const SavedTexFile({
    required this.name,
    required this.path,
  });
}

class OpenedPdfFile {
  final String name;
  final String? path;
  final Uint8List? bytes;

  const OpenedPdfFile({
    required this.name,
    this.path,
    this.bytes,
  });
}

/// Cross-platform `.tex` file reader/writer with UTF-8 / ISO-8859-1 preservation.
class TexFileService {
  /// Decodes bytes strictly as UTF-8, falling back to Latin-1 for legacy `.tex` files.
  static ({String content, TextFileEncoding encoding}) decodeTexBytes(Uint8List bytes) {
    try {
      return (
        content: utf8.decode(bytes, allowMalformed: false),
        encoding: TextFileEncoding.utf8,
      );
    } on FormatException {
      return (
        content: latin1.decode(bytes),
        encoding: TextFileEncoding.latin1,
      );
    }
  }

  static Uint8List encodeTex(String content, TextFileEncoding encoding) {
    if (encoding == TextFileEncoding.latin1) {
      return Uint8List.fromList(latin1.encode(content));
    }
    return Uint8List.fromList(utf8.encode(content));
  }

  static Future<OpenedTexFile?> pickAndOpen() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['tex'],
    );
    if (files.isEmpty) return null;

    final file = files.first;
    final bytes = await file.readAsBytes();
    final decoded = decodeTexBytes(bytes);

    return OpenedTexFile(
      name: file.name,
      path: file.path,
      content: decoded.content,
      encoding: decoded.encoding,
    );
  }

  static Future<OpenedTexFile?> openTexByPath(String path) async {
    final bytes = await readDirectFile(path);
    if (bytes == null) return null;
    final decoded = decodeTexBytes(bytes);
    return OpenedTexFile(
      name: fileNameFromPathOrUri(path),
      path: path,
      content: decoded.content,
      encoding: decoded.encoding,
    );
  }

  static Future<OpenedPdfFile?> pickAndOpenPdf() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    if (files.isEmpty) return null;

    final file = files.first;
    final path = file.path;
    final bytes = (path == null || path.isEmpty) ? await file.readAsBytes() : null;
    return OpenedPdfFile(
      name: file.name,
      path: path,
      bytes: bytes,
    );
  }

  static Future<OpenedPdfFile?> openPdfByPath(String path) async {
    final bytes = await readDirectFile(path);
    if (bytes == null) return null;
    return OpenedPdfFile(
      name: fileNameFromPathOrUri(path),
      path: path,
    );
  }

  static Future<SavedTexFile?> save({
    required String content,
    required String suggestedName,
    required TextFileEncoding encoding,
    String? existingPath,
  }) async {
    final bytes = encodeTex(content, encoding);
    if (existingPath != null && existingPath.isNotEmpty) {
      final wroteDirectly = await writeDirectFile(existingPath, bytes);
      if (wroteDirectly) {
        return SavedTexFile(
          name: fileNameFromPathOrUri(existingPath),
          path: existingPath,
        );
      }
    }
    return saveAs(
      content: content,
      suggestedName: suggestedName,
      encoding: encoding,
    );
  }

  static Future<SavedTexFile?> saveAs({
    required String content,
    required String suggestedName,
    required TextFileEncoding encoding,
  }) async {
    final fileName = suggestedName.endsWith('.tex')
        ? suggestedName
        : '$suggestedName.tex';
    final bytes = encodeTex(content, encoding);
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Save LaTeX Document',
      fileName: fileName,
      mimeType: 'application/x-tex',
      bytes: bytes,
    );
    if (uri == null) return null;

    final path = uri.scheme == 'file' ? uri.toFilePath() : null;
    final name = path != null ? fileNameFromPathOrUri(path) : fileName;
    return SavedTexFile(name: name, path: path);
  }

  /// Exports a compiled PDF from either in-memory bytes (Web/remote) or a
  /// local file path (desktop) via the platform save dialog.
  static Future<SavedTexFile?> exportPdf({
    required String suggestedName,
    String? pdfPath,
    List<int>? pdfBytes,
  }) async {
    Uint8List? bytes;
    if (pdfBytes != null && pdfBytes.isNotEmpty) {
      bytes = Uint8List.fromList(pdfBytes);
    } else if (pdfPath != null && pdfPath.isNotEmpty) {
      bytes = await readDirectFile(pdfPath);
    }
    if (bytes == null || bytes.isEmpty) {
      throw StateError('No compiled PDF data available to export.');
    }

    final base = suggestedName.toLowerCase().endsWith('.tex')
        ? suggestedName.substring(0, suggestedName.length - 4)
        : suggestedName;
    final fileName = base.toLowerCase().endsWith('.pdf') ? base : '$base.pdf';

    final uri = await FilePicker.saveFile(
      dialogTitle: 'Export PDF',
      fileName: fileName,
      mimeType: 'application/pdf',
      bytes: bytes,
    );
    if (uri == null) return null;

    final path = uri.scheme == 'file' ? uri.toFilePath() : null;
    final name = path != null ? fileNameFromPathOrUri(path) : fileName;
    return SavedTexFile(name: name, path: path);
  }
}
