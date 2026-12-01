import 'dart:convert';

/// Payload serializável de backup completo de recordes e configurações do app.
class BackupPayload {
  /// Versão de schema gerada nas exportações atuais.
  static const int currentSchemaVersion = 2;

  /// Versão de schema mais antiga ainda aceita na leitura.
  ///
  /// Backups v1 (sem o bloco `pilotProgress`) continuam legíveis para não
  /// quebrar a restauração de saves antigos.
  static const int minimumSupportedSchemaVersion = 1;

  final int schemaVersion;
  final String exportedAt;
  final Map<String, dynamic> records;
  final Map<String, dynamic>? acroSettings;
  final Map<String, dynamic>? droneTuning;
  final Map<String, dynamic>? controlSettings;
  final Map<String, dynamic>? workshop;
  final Map<String, dynamic>? pilotProgress;

  const BackupPayload({
    this.schemaVersion = currentSchemaVersion,
    required this.exportedAt,
    required this.records,
    this.acroSettings,
    this.droneTuning,
    this.controlSettings,
    this.workshop,
    this.pilotProgress,
  });

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'exportedAt': exportedAt,
        'records': records,
        if (acroSettings != null) 'acroSettings': acroSettings,
        if (droneTuning != null) 'droneTuning': droneTuning,
        if (controlSettings != null) 'controlSettings': controlSettings,
        if (workshop != null) 'workshop': workshop,
        if (pilotProgress != null) 'pilotProgress': pilotProgress,
      };
}

/// Serviço para exportação e importação validada de backups em JSON.
class BackupService {
  const BackupService._();

  /// Serializa [payload] em JSON legível e identado.
  static String encode(BackupPayload payload) {
    if (payload.schemaVersion != BackupPayload.currentSchemaVersion) {
      throw FormatException(
        'Versão de schema inválida para exportação: ${payload.schemaVersion} '
        '(esperado ${BackupPayload.currentSchemaVersion}).',
      );
    }
    if (payload.exportedAt.trim().isEmpty ||
        DateTime.tryParse(payload.exportedAt) == null) {
      throw const FormatException(
        'Campo exportedAt deve ser uma data ISO-8601 válida.',
      );
    }
    return const JsonEncoder.withIndent('  ').convert(payload.toJson());
  }

  /// Faz o parsing e validação estrita de [rawJson], lançando [FormatException]
  /// descritiva em caso de JSON inválido, schema ausente ou incompatível.
  static BackupPayload decode(String rawJson) {
    final trimmed = rawJson.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Backup JSON vazio.');
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(trimmed);
    } on FormatException catch (e) {
      throw FormatException('JSON inválido no backup: ${e.message}');
    }

    if (decoded is! Map) {
      throw const FormatException(
        'Estrutura raiz do backup inválida: esperado objeto JSON.',
      );
    }

    final map = Map<String, dynamic>.from(decoded);

    if (!map.containsKey('schemaVersion') || map['schemaVersion'] == null) {
      throw const FormatException(
        'Campo obrigatório "schemaVersion" ausente no backup.',
      );
    }

    final rawSchema = map['schemaVersion'];
    if (rawSchema is! int) {
      throw FormatException(
        'Campo "schemaVersion" inválido: esperado inteiro, recebido ${rawSchema.runtimeType}.',
      );
    }

    if (rawSchema < BackupPayload.minimumSupportedSchemaVersion ||
        rawSchema > BackupPayload.currentSchemaVersion) {
      throw FormatException(
        'Versão de schema incompatível: $rawSchema '
        '(suportada: ${BackupPayload.minimumSupportedSchemaVersion}-'
        '${BackupPayload.currentSchemaVersion}).',
      );
    }

    final rawExportedAt = map['exportedAt'];
    if (rawExportedAt is! String ||
        rawExportedAt.trim().isEmpty ||
        DateTime.tryParse(rawExportedAt) == null) {
      throw const FormatException(
        'Campo "exportedAt" ausente ou inválido (esperado timestamp ISO-8601).',
      );
    }

    final rawRecords = map['records'];
    if (rawRecords is! Map) {
      throw const FormatException(
        'Campo obrigatório "records" ausente ou inválido: esperado objeto JSON.',
      );
    }

    Map<String, dynamic>? parseOptionalMap(String fieldName) {
      if (!map.containsKey(fieldName) || map[fieldName] == null) {
        return null;
      }
      final value = map[fieldName];
      if (value is! Map) {
        throw FormatException(
          'Campo opcional "$fieldName" inválido: esperado objeto JSON.',
        );
      }
      return Map<String, dynamic>.from(value);
    }

    return BackupPayload(
      schemaVersion: rawSchema,
      exportedAt: rawExportedAt,
      records: Map<String, dynamic>.from(rawRecords),
      acroSettings: parseOptionalMap('acroSettings'),
      droneTuning: parseOptionalMap('droneTuning'),
      controlSettings: parseOptionalMap('controlSettings'),
      workshop: parseOptionalMap('workshop'),
      pilotProgress: parseOptionalMap('pilotProgress'),
    );
  }
}
