import 'package:myleaf_core/myleaf_core.dart';
import 'package:myleaf_platform_remote/myleaf_platform_remote.dart';

LaTeXCompiler createPlatformCompiler() {
  return RemoteLaTeXCompiler(
    endpoint: Uri.parse('https://compile.myleaf.app'),
  );
}
