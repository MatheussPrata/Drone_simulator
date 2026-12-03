import 'dart:convert';
import 'dart:io';

/// Busca um catálogo JSON remoto via `dart:io` (Android/iOS/Desktop/Testes).
Future<String> fetchCatalogUrl(String target, Duration timeout) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final request = await client.getUrl(Uri.parse(target)).timeout(timeout);
    final response = await request.close().timeout(timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException(
        'Falha ao baixar catálogo remoto: HTTP ${response.statusCode}',
        uri: Uri.parse(target),
      );
    }
    return await utf8.decoder.bind(response).join().timeout(timeout);
  } finally {
    client.close(force: true);
  }
}
