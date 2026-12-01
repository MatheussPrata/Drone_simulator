import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/mission_objective.dart';
import 'package:drone_simulator/models/radio.dart';
import 'package:drone_simulator/models/workshop.dart';
import 'package:drone_simulator/models/workshop_parts.dart';
import 'package:drone_simulator/services/mission_catalog_service.dart';

class RemoteCatalogPolicy {
  final bool? defaultAllUnlocked;
  final Set<String> perDroneFields;
  final Set<String> globalFields;

  const RemoteCatalogPolicy({
    this.defaultAllUnlocked,
    this.perDroneFields = const {},
    this.globalFields = const {},
  });

  Map<String, dynamic> toJson() => {
        if (defaultAllUnlocked != null)
          'defaultAllUnlocked': defaultAllUnlocked,
        'perDroneFields': perDroneFields.toList()..sort(),
        'globalFields': globalFields.toList()..sort(),
      };

  factory RemoteCatalogPolicy.fromJson(Map<String, dynamic> json) {
    Set<String> parseSet(dynamic raw) {
      if (raw is List) {
        return Set<String>.unmodifiable({
          for (final value in raw)
            if (value is String && value.isNotEmpty) value,
        });
      }
      return const {};
    }

    return RemoteCatalogPolicy(
      defaultAllUnlocked: json['defaultAllUnlocked'] is bool
          ? json['defaultAllUnlocked'] as bool
          : null,
      perDroneFields: parseSet(json['perDroneFields']),
      globalFields: parseSet(json['globalFields']),
    );
  }
}

class RemoteCatalogPayload {
  static const int currentSchemaVersion = 1;

  /// Maior versão de schema que esta build consegue interpretar com segurança.
  static const int kSupportedSchemaVersion = currentSchemaVersion;

  final int schemaVersion;
  final String catalogVersion;
  final String updatedAt;
  final RemoteCatalogPolicy policy;
  final List<DroneModel> drones;
  final List<MotorPart> motors;
  final List<PropellerPart> propellers;
  final List<CameraPart> cameras;
  final List<BatteryPart> batteries;
  final List<GpsPart> gpsModules;
  final List<DecalStyle> decals;
  final List<RadioModel> radios;
  final List<CampaignMissionDef> campaignMissions;

  RemoteCatalogPayload({
    this.schemaVersion = currentSchemaVersion,
    this.catalogVersion = '',
    this.updatedAt = '',
    this.policy = const RemoteCatalogPolicy(),
    this.drones = const [],
    this.motors = const [],
    this.propellers = const [],
    this.cameras = const [],
    this.batteries = const [],
    this.gpsModules = const [],
    this.decals = const [],
    this.radios = const [],
    this.campaignMissions = const [],
  });

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'catalogVersion': catalogVersion,
        'updatedAt': updatedAt,
        'policy': policy.toJson(),
        'drones': drones.map(_droneToJson).toList(),
        'motors': motors.map((part) => part.toJson()).toList(),
        'propellers': propellers.map((part) => part.toJson()).toList(),
        'cameras': cameras.map((part) => part.toJson()).toList(),
        'batteries': batteries.map((part) => part.toJson()).toList(),
        'gpsModules': gpsModules.map((part) => part.toJson()).toList(),
        'decals': decals.map((part) => part.toJson()).toList(),
        'radios': radios.map((radio) => radio.toJson()).toList(),
        if (campaignMissions.isNotEmpty)
          'campaignMissions':
              campaignMissions.map((m) => m.toJson()).toList(),
      };

  factory RemoteCatalogPayload.fromJson(Map<String, dynamic> json) {
    final rawPolicy = json['policy'];

    List<T> parseList<T>(
      dynamic raw,
      T Function(Map<String, dynamic>) parser,
    ) {
      if (raw is! List) return const [];
      final result = <T>[];
      for (final item in raw) {
        if (item is Map) {
          try {
            result.add(parser(Map<String, dynamic>.from(item)));
          } catch (_) {
            continue;
          }
        }
      }
      return List<T>.unmodifiable(result);
    }

    return RemoteCatalogPayload(
      schemaVersion:
          (json['schemaVersion'] as num?)?.toInt() ?? currentSchemaVersion,
      catalogVersion: (json['catalogVersion'] as String?) ?? '',
      updatedAt: (json['updatedAt'] as String?) ?? '',
      policy: rawPolicy is Map
          ? RemoteCatalogPolicy.fromJson(
              Map<String, dynamic>.from(rawPolicy),
            )
          : const RemoteCatalogPolicy(),
      drones: parseList<DroneModel>(json['drones'], _droneFromJson),
      motors: parseList<MotorPart>(json['motors'], MotorPart.fromJson),
      propellers: parseList<PropellerPart>(
        json['propellers'],
        PropellerPart.fromJson,
      ),
      cameras: parseList<CameraPart>(json['cameras'], CameraPart.fromJson),
      batteries: parseList<BatteryPart>(
        json['batteries'],
        BatteryPart.fromJson,
      ),
      gpsModules: parseList<GpsPart>(json['gpsModules'], GpsPart.fromJson),
      decals: parseList<DecalStyle>(json['decals'], DecalStyle.fromJson),
      radios: parseList<RadioModel>(json['radios'], RadioModel.fromJson),
      campaignMissions: parseList<CampaignMissionDef>(
        json['campaignMissions'],
        CampaignMissionDef.fromJson,
      ),
    );
  }
}

typedef RemoteCatalogHttpFetcher = Future<String> Function(String url);

class RemoteCatalogService {
  static const String defaultUrl =
      'https://raw.githubusercontent.com/MatheussPrata/Drone_simulator/main/catalog/workshop_catalog.json';

  static const String bundledCatalogAsset = 'catalog/workshop_catalog.json';

  final String url;
  final RemoteCatalogHttpFetcher? httpFetcher;
  final Duration timeout;

  RemoteCatalogService({
    this.url = defaultUrl,
    this.httpFetcher,
    this.timeout = const Duration(seconds: 5),
  });

  /// Mescla listas de catálogo por ID: itens do payload substituem apenas o
  /// item de mesmo ID e itens ausentes no payload são preservados.
  static List<T> mergeById<T>(
    List<T> base,
    List<T> incoming,
    String Function(T item) idOf,
  ) {
    if (incoming.isEmpty) return base;
    final merged = <String, T>{};
    final order = <String>[];
    for (final item in base) {
      final id = idOf(item);
      if (id.isEmpty) continue;
      merged[id] = item;
      order.add(id);
    }
    for (final item in incoming) {
      final id = idOf(item);
      if (id.isEmpty) continue;
      if (!merged.containsKey(id)) order.add(id);
      merged[id] = item;
    }
    return [for (final id in order) merged[id]!];
  }

  /// Aplica o payload OTA sobre o catálogo atual com merge por ID.
  ///
  /// Se [applyPolicy] for false a política de liberação global é preservada,
  /// útil ao carregar o catálogo base empacotado no app. Em qualquer erro os
  /// catálogos são restaurados a partir de um snapshot antes da exceção.
  void applyPayloadToCatalogs(
    RemoteCatalogPayload payload, {
    bool applyPolicy = true,
  }) {
    _validateSchemaVersion(payload.schemaVersion);
    final snapshot = _CatalogSnapshot.capture();
    try {
      final unlockedPolicy = payload.policy.defaultAllUnlocked;
      if (applyPolicy && unlockedPolicy != null) {
        WorkshopCatalog.defaultAllUnlocked = unlockedPolicy;
      }
      if (payload.drones.isNotEmpty) {
        WorkshopCatalog.applyOverrides(
          mergeById<DroneModel>(
            WorkshopCatalog.all,
            payload.drones,
            (d) => d.id,
          ),
        );
      }
      if (payload.motors.isNotEmpty ||
          payload.propellers.isNotEmpty ||
          payload.cameras.isNotEmpty ||
          payload.batteries.isNotEmpty ||
          payload.gpsModules.isNotEmpty ||
          payload.decals.isNotEmpty) {
        WorkshopPartsCatalog.applyOverrides(
          motors: payload.motors.isEmpty
              ? null
              : mergeById<MotorPart>(
                  WorkshopPartsCatalog.motors,
                  payload.motors,
                  (p) => p.id,
                ),
          propellers: payload.propellers.isEmpty
              ? null
              : mergeById<PropellerPart>(
                  WorkshopPartsCatalog.propellers,
                  payload.propellers,
                  (p) => p.id,
                ),
          cameras: payload.cameras.isEmpty
              ? null
              : mergeById<CameraPart>(
                  WorkshopPartsCatalog.cameras,
                  payload.cameras,
                  (p) => p.id,
                ),
          batteries: payload.batteries.isEmpty
              ? null
              : mergeById<BatteryPart>(
                  WorkshopPartsCatalog.batteries,
                  payload.batteries,
                  (p) => p.id,
                ),
          gpsModules: payload.gpsModules.isEmpty
              ? null
              : mergeById<GpsPart>(
                  WorkshopPartsCatalog.gpsModules,
                  payload.gpsModules,
                  (p) => p.id,
                ),
          decals: payload.decals.isEmpty
              ? null
              : mergeById<DecalStyle>(
                  WorkshopPartsCatalog.decals,
                  payload.decals,
                  (p) => p.id,
                ),
        );
      }
      if (payload.radios.isNotEmpty) {
        RadioCatalog.applyOverrides(
          mergeById<RadioModel>(
            RadioCatalog.all,
            payload.radios,
            (r) => r.id,
          ),
        );
      }
      if (payload.campaignMissions.isNotEmpty) {
        MissionCatalogService.instance
            .applyRemoteMissions(payload.campaignMissions);
      }
    } catch (_) {
      snapshot.restore();
      rethrow;
    }
  }

  static void _validateSchemaVersion(int version) {
    if (version < 1 || version > RemoteCatalogPayload.kSupportedSchemaVersion) {
      throw FormatException(
        'Catálogo remoto com schemaVersion incompatível: $version '
        '(suportado até ${RemoteCatalogPayload.kSupportedSchemaVersion}).',
      );
    }
  }

  static RemoteCatalogPayload decodePayload(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      throw const FormatException(
        'Catálogo remoto inválido: esperado objeto JSON.',
      );
    }
    final map = Map<String, dynamic>.from(decoded);
    final rawVersion = map['schemaVersion'];
    if (rawVersion is! num || rawVersion.toInt() != rawVersion) {
      throw FormatException(
        'Catálogo remoto com schemaVersion inválido: $rawVersion.',
      );
    }
    _validateSchemaVersion(rawVersion.toInt());
    return RemoteCatalogPayload.fromJson(map);
  }

  /// Carrega o catálogo empacotado em `catalog/workshop_catalog.json` como
  /// base de fallback. Retorna null se o asset não estiver disponível.
  Future<RemoteCatalogPayload?> loadBundledFallback() async {
    try {
      final raw = await rootBundle.loadString(bundledCatalogAsset);
      return decodePayload(raw);
    } catch (_) {
      return null;
    }
  }

  Future<RemoteCatalogPayload?> fetchAndApply() async {
    final base = await loadBundledFallback();
    if (base != null) {
      try {
        applyPayloadToCatalogs(base, applyPolicy: false);
      } catch (_) {
        return null;
      }
    }
    final payload = await fetch();
    if (payload == null) return null;
    try {
      applyPayloadToCatalogs(payload);
      return payload;
    } catch (_) {
      return null;
    }
  }

  Future<RemoteCatalogPayload?> fetch() async {
    try {
      final raw = await _fetchBody(url);
      return decodePayload(raw);
    } catch (_) {
      return null;
    }
  }

  Future<String> _fetchBody(String target) async {
    final fetcher = httpFetcher;
    if (fetcher != null) {
      return fetcher(target).timeout(timeout);
    }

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
}

/// Fotografia dos catálogos globais usada para rollback seguro.
class _CatalogSnapshot {
  final List<DroneModel> drones;
  final List<MotorPart> motors;
  final List<PropellerPart> propellers;
  final List<CameraPart> cameras;
  final List<BatteryPart> batteries;
  final List<GpsPart> gpsModules;
  final List<DecalStyle> decals;
  final List<RadioModel> radios;
  final bool defaultAllUnlocked;

  const _CatalogSnapshot({
    required this.drones,
    required this.motors,
    required this.propellers,
    required this.cameras,
    required this.batteries,
    required this.gpsModules,
    required this.decals,
    required this.radios,
    required this.defaultAllUnlocked,
  });

  factory _CatalogSnapshot.capture() => _CatalogSnapshot(
        drones: List<DroneModel>.unmodifiable(WorkshopCatalog.all),
        motors: List<MotorPart>.unmodifiable(WorkshopPartsCatalog.motors),
        propellers:
            List<PropellerPart>.unmodifiable(WorkshopPartsCatalog.propellers),
        cameras: List<CameraPart>.unmodifiable(WorkshopPartsCatalog.cameras),
        batteries:
            List<BatteryPart>.unmodifiable(WorkshopPartsCatalog.batteries),
        gpsModules: List<GpsPart>.unmodifiable(WorkshopPartsCatalog.gpsModules),
        decals: List<DecalStyle>.unmodifiable(WorkshopPartsCatalog.decals),
        radios: List<RadioModel>.unmodifiable(RadioCatalog.all),
        defaultAllUnlocked: WorkshopCatalog.defaultAllUnlocked,
      );

  void restore() {
    WorkshopCatalog.defaultAllUnlocked = defaultAllUnlocked;
    WorkshopCatalog.applyOverrides(drones);
    WorkshopPartsCatalog.applyOverrides(
      motors: motors,
      propellers: propellers,
      cameras: cameras,
      batteries: batteries,
      gpsModules: gpsModules,
      decals: decals,
    );
    RadioCatalog.applyOverrides(radios);
  }
}

DroneProfile _profileForType(dynamic raw) {
  if (raw is String) {
    for (final profile in DroneProfile.all) {
      if (profile.type.name == raw) return profile;
    }
  }
  return DroneProfile.fpvRacer;
}

DroneFrameType _frameTypeFromJson(dynamic raw, DroneProfile profile) {
  if (raw is String) {
    for (final frameType in DroneFrameType.values) {
      if (frameType.name == raw) return frameType;
    }
  }
  if (profile.type == DroneProfileType.mini249g) return DroneFrameType.mini;
  if (profile.type == DroneProfileType.proCine900g) {
    return DroneFrameType.cinema;
  }
  return DroneFrameType.racer;
}

DroneModel _droneFromJson(Map<String, dynamic> json) {
  final rawProfile = json['profile'];
  final profile = _profileForType(
    json['profileType'] ?? (rawProfile is Map ? rawProfile['type'] : null),
  );

  return DroneModel(
    id: (json['id'] as String?) ?? '',
    name: (json['name'] as String?) ?? '',
    category: (json['category'] as String?) ?? '',
    description: (json['description'] as String?) ?? '',
    profile: profile,
    frameType: _frameTypeFromJson(json['frameType'], profile),
    priceCoins: (json['priceCoins'] as num?)?.toInt() ?? 0,
    unlockedByDefault: (json['unlockedByDefault'] as bool?) ?? false,
    defaultLedHex: (json['defaultLedHex'] as String?) ?? '#00d4ff',
    defaultArmHex: (json['defaultArmHex'] as String?) ?? '#181a1c',
    massMultiplier: (json['massMultiplier'] as num?)?.toDouble() ?? 1.0,
    thrustMultiplier: (json['thrustMultiplier'] as num?)?.toDouble() ?? 1.0,
    batteryMultiplier: (json['batteryMultiplier'] as num?)?.toDouble() ?? 1.0,
    speedRating: (json['speedRating'] as num?)?.toDouble() ?? 0.0,
    agilityRating: (json['agilityRating'] as num?)?.toDouble() ?? 0.0,
    batteryRating: (json['batteryRating'] as num?)?.toDouble() ?? 0.0,
    stabilityRating: (json['stabilityRating'] as num?)?.toDouble() ?? 0.0,
  );
}

Map<String, dynamic> _droneToJson(DroneModel model) => {
      'id': model.id,
      'name': model.name,
      'category': model.category,
      'description': model.description,
      'profileType': model.profile.type.name,
      'frameType': model.frameType.name,
      'priceCoins': model.priceCoins,
      'unlockedByDefault': model.unlockedByDefault,
      'defaultLedHex': model.defaultLedHex,
      'defaultArmHex': model.defaultArmHex,
      'massMultiplier': model.massMultiplier,
      'thrustMultiplier': model.thrustMultiplier,
      'batteryMultiplier': model.batteryMultiplier,
      'speedRating': model.speedRating,
      'agilityRating': model.agilityRating,
      'batteryRating': model.batteryRating,
      'stabilityRating': model.stabilityRating,
    };
