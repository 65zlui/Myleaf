import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:myleaf_core/myleaf_core.dart';

/// Cloud compilation backend used where local subprocesses are unavailable
/// (Chromebook Web/PWA, iOS, and Android).
class RemoteLaTeXCompiler implements LaTeXCompiler {
  final Uri endpoint;
  final http.Client _client;

  RemoteLaTeXCompiler({
    required this.endpoint,
    http.Client? client,
  }) : _client = client ?? http.Client();

  @override
  Future<String?> detectEngineVersion() async {
    try {
      final response = await _client.get(endpoint.resolve('/health'));
      if (response.statusCode != 200) return null;
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return json['engine'] as String?;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<CompilationResult> compile({
    required String source,
    String? documentPath,
    TextFileEncoding encoding = TextFileEncoding.utf8,
    String? bundleUrl,
  }) async {
    final stopwatch = Stopwatch()..start();
    final preflight = LaTeXPreflight.prepareForTectonic(source);
    final preflightHeader = preflight.formatLogHeader();
    final cleanBundle = bundleUrl?.trim() ?? '';
    try {
      final response = await _client.post(
        endpoint.resolve('/compile'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'source': preflight.source,
          'encoding': encoding.name,
          if (cleanBundle.isNotEmpty) 'bundleUrl': cleanBundle,
        }),
      );
      if (response.statusCode == 200) {
        return CompilationResult.success(
          pdfBytes: response.bodyBytes,
          log: preflightHeader,
          timings: CompilationTimings(
            engine: stopwatch.elapsed,
            total: stopwatch.elapsed,
          ),
        );
      }
      final body = response.body;
      final fullLog = preflightHeader.isEmpty
          ? body
          : (body.isEmpty ? preflightHeader : '$preflightHeader\n\n$body');
      return CompilationResult.failure(
        errorMessage: 'Remote compile failed (HTTP ${response.statusCode})',
        log: fullLog,
        timings: CompilationTimings(
          engine: stopwatch.elapsed,
          total: stopwatch.elapsed,
        ),
      );
    } catch (error) {
      return CompilationResult.failure(
        errorMessage: error.toString(),
        log: '',
        timings: CompilationTimings(total: stopwatch.elapsed),
      );
    }
  }
}
