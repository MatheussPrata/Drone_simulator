// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:html' as html;

/// Busca um catálogo JSON remoto no navegador via `HttpRequest`.
Future<String> fetchCatalogUrl(String target, Duration timeout) async {
  final req = await html.HttpRequest.request(
    target,
    method: 'GET',
    responseType: 'text',
  ).timeout(timeout);
  final status = req.status ?? 0;
  if (status < 200 || status >= 300) {
    throw StateError('Falha ao baixar catálogo remoto: HTTP $status');
  }
  return req.responseText ?? '';
}
