// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:html' as html;

import 'package:drone_simulator/services/key_value_store.dart';

/// Persistência em `window.localStorage` para Flutter Web, com fallback em memória.
class WebLocalStorageKeyValueStore implements KeyValueStore {
  static final InMemoryKeyValueStore _fallback = InMemoryKeyValueStore();

  @override
  Future<String?> getString(String key) async {
    try {
      final value = html.window.localStorage[key];
      if (value != null) return value;
    } catch (_) {
      // Navegação privada ou storage bloqueado cai no fallback em memória.
    }
    return _fallback.getString(key);
  }

  @override
  Future<void> setString(String key, String value) async {
    await _fallback.setString(key, value);
    try {
      html.window.localStorage[key] = value;
    } catch (_) {
      // Quota excedida ou storage indisponível mantém fallback em memória.
    }
  }
}

/// Cria o armazenamento padrão para o navegador Web.
KeyValueStore createPlatformKeyValueStore() => WebLocalStorageKeyValueStore();
