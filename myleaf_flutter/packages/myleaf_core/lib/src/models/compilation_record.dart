class CompilationTimings {
  final Duration preparation;
  final Duration engine;
  final Duration pdfCache;
  final Duration total;

  const CompilationTimings({
    this.preparation = Duration.zero,
    this.engine = Duration.zero,
    this.pdfCache = Duration.zero,
    this.total = Duration.zero,
  });
}

class CompilationRecord {
  final DateTime date;
  final CompilationTimings timings;
  final bool success;
  final String engineVersion;
  final int pdfBytes;

  const CompilationRecord({
    required this.date,
    required this.timings,
    required this.success,
    required this.engineVersion,
    required this.pdfBytes,
  });
}

class CompilationResult {
  final bool success;
  final String? pdfPath;
  final List<int>? pdfBytes;
  final String log;
  final String? logFilePath;
  final String? errorMessage;
  final CompilationTimings timings;

  const CompilationResult.success({
    this.pdfPath,
    this.pdfBytes,
    required this.log,
    this.logFilePath,
    required this.timings,
  })  : success = true,
        errorMessage = null;

  const CompilationResult.failure({
    required this.errorMessage,
    required this.log,
    this.logFilePath,
    required this.timings,
  })  : success = false,
        pdfPath = null,
        pdfBytes = null;
}
