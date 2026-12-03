import 'package:flutter/services.dart';

/// Abstração simples de armazenamento chave-valor para persistência local.
abstract class KeyValueStore {
  Future<String?> getString(String key);
  Future<void> setString(String key, String value);
}

/// Armazenamento em memória (usado em testes e fallback quando canal nativo indisponível).
class InMemoryKeyValueStore implements KeyValueStore {
  final Map<String, String> _data = {};

  @override
  Future<String?> getString(String key) async => _data[key];

  @override
  Future<void> setString(String key, String value) async {
    _data[key] = value;
  }
}

/// Implementação nativa Android via MethodChannel (SharedPreferences) com fallback seguro.
class MethodChannelKeyValueStore implements KeyValueStore {
  static const MethodChannel _channel =
      MethodChannel('com.dronesim.drone_simulator/storage');
  static final InMemoryKeyValueStore _fallback = InMemoryKeyValueStore();

  @override
  Future<String?> getString(String key) async {
    try {
      final val = await _channel.invokeMethod<String>('load', {'key': key});
      return val ?? await _fallback.getString(key);
    } catch (_) {
      return _fallback.getString(key);
    }
  }

  @override
  Future<void> setString(String key, String value) async {
    await _fallback.setString(key, value);
    try {
      await _channel.invokeMethod<bool>('save', {'key': key, 'value': value});
    } catch (_) {
      // Em testes unitários / headless sem Android host, mantém fallback em memória.
    }
  }
}
