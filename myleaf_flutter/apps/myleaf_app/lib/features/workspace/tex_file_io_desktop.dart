import 'dart:io';
import 'dart:typed_data';

Future<bool> writeDirectFile(String path, Uint8List bytes) async {
  await File(path).writeAsBytes(bytes, flush: true);
  return true;
}

Future<Uint8List?> readDirectFile(String path) async {
  final file = File(path);
  if (!await file.exists()) return null;
  return file.readAsBytes();
}

String fileNameFromPathOrUri(String pathOrUri) {
  final parsed = Uri.tryParse(pathOrUri);
  final raw = (parsed != null && parsed.scheme == 'file')
      ? parsed.toFilePath()
      : pathOrUri;
  final parts = raw.split(RegExp(r'[/\\]'));
  return parts.isNotEmpty && parts.last.isNotEmpty ? parts.last : 'document.tex';
}
