import 'package:drone_simulator/services/key_value_store.dart';

/// Cria o armazenamento padrão para Android/iOS/Desktop/Testes.
KeyValueStore createPlatformKeyValueStore() => MethodChannelKeyValueStore();
