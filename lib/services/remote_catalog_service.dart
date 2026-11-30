import 'dart:convert';
import 'dart:io';

import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/radio.dart';
import 'package:drone_simulator/models/workshop.dart';
import 'package:drone_simulator/models/workshop_parts.dart';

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
    );
  }
}

typedef RemoteCatalogHttpFetcher = Future<String> Function(String url);

class RemoteCatalogService {
  static const String defaultUrl =
      'https://raw.githubusercontent.com/MatheussPrata/Drone_simulator/main/catalog/workshop_catalog.json';

  final String url;
  final RemoteCatalogHttpFetcher? httpFetcher;
  final Duration timeout;

  RemoteCatalogService({
    this.url = defaultUrl,
    this.httpFetcher,
    this.timeout = const Duration(seconds: 5),
  });

  void applyPayloadToCatalogs(RemoteCatalogPayload payload) {
    final unlockedPolicy = payload.policy.defaultAllUnlocked;
    if (unlockedPolicy != null) {
      WorkshopCatalog.defaultAllUnlocked = unlockedPolicy;
    }
    if (payload.drones.isNotEmpty) {
      WorkshopCatalog.applyOverrides(payload.drones);
    }
    if (payload.motors.isNotEmpty ||
        payload.propellers.isNotEmpty ||
        payload.cameras.isNotEmpty ||
        payload.batteries.isNotEmpty ||
        payload.gpsModules.isNotEmpty ||
        payload.decals.isNotEmpty) {
      WorkshopPartsCatalog.applyOverrides(
        motors: payload.motors.isEmpty ? null : payload.motors,
        propellers: payload.propellers.isEmpty ? null : payload.propellers,
        cameras: payload.cameras.isEmpty ? null : payload.cameras,
        batteries: payload.batteries.isEmpty ? null : payload.batteries,
        gpsModules: payload.gpsModules.isEmpty ? null : payload.gpsModules,
        decals: payload.decals.isEmpty ? null : payload.decals,
      );
    }
    if (payload.radios.isNotEmpty) {
      RadioCatalog.applyOverrides(payload.radios);
    }
  }

  static RemoteCatalogPayload decodePayload(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      throw const FormatException(
        'Catálogo remoto inválido: esperado objeto JSON.',
      );
    }
    return RemoteCatalogPayload.fromJson(
      Map<String, dynamic>.from(decoded),
    );
  }

  Future<RemoteCatalogPayload?> fetchAndApply() async {
    final payload = await fetch();
    if (payload == null) return null;
    applyPayloadToCatalogs(payload);
    return payload;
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
