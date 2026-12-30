import 'dart:typed_data';

Future<bool> writeDirectFile(String path, Uint8List bytes) async {
  return false;
}

Future<Uint8List?> readDirectFile(String path) async {
  return null;
}

String fileNameFromPathOrUri(String pathOrUri) {
  final parts = pathOrUri.split(RegExp(r'[/\\]'));
  return parts.isNotEmpty && parts.last.isNotEmpty ? parts.last : 'document.tex';
}
