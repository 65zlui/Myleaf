import 'dart:convert';
import 'dart:io';

import 'update_checker_service.dart';

Future<LatestReleaseInfo?> fetchLatestReleaseImpl() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client.getUrl(
      Uri.parse('https://api.github.com/repos/65zlui/Myleaf/releases/latest'),
    );
    request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
    request.headers.set(HttpHeaders.userAgentHeader, 'myleaf-flutter');
    final response = await request.close().timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) return null;

    final body = await response.transform(utf8.decoder).join();
    final json = jsonDecode(body) as Map<String, dynamic>;
    final tag = (json['tag_name'] as String?)?.trim() ?? '';
    if (tag.isEmpty) return null;

    return LatestReleaseInfo(
      version: tag.startsWith('v') ? tag.substring(1) : tag,
      tag: tag,
      url: (json['html_url'] as String?) ?? 'https://github.com/65zlui/Myleaf/releases',
      notes: (json['body'] as String?) ?? '',
    );
  } finally {
    client.close(force: true);
  }
}
