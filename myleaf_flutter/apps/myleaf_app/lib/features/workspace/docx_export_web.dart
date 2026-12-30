import 'dart:typed_data';

import 'package:myleaf_core/myleaf_core.dart';

Future<Uint8List> convertTexToDocxImpl({
  required String source,
  required TextFileEncoding encoding,
  String? workingDirectory,
}) async {
  throw UnsupportedError(
    'Word (.docx) export via Pandoc is currently available on desktop builds.',
  );
}
