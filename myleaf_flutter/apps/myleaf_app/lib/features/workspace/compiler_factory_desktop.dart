import 'package:myleaf_core/myleaf_core.dart';
import 'package:myleaf_platform_desktop/myleaf_platform_desktop.dart';

LaTeXCompiler createPlatformCompiler() {
  return LocalLaTeXCompiler(paths: DesktopPaths());
}
