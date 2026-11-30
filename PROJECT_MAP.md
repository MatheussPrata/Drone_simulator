# Mapeamento do Projeto — Drone Simulator

> Gerado automaticamente pela skill `project-map-sync` em **2026-11-30 18:31 UTC**.
> Para atualizar após mudanças no código, execute: `python3 .agents/skills/project-map-sync/scripts/update_project_map.py`

## Visão Geral Quantitativa

| Métrica | Valor |
|---|---:|
| Arquivos Dart em `lib/` | 48 (33,071 linhas) |
| Cena 3D (`assets/scene3d/index.html`) | 5,387 linhas |
| Arquivos de teste em `test/` | 44 (11,376 linhas) |
| Mapas jogáveis (`FlightMap`) | 6 |
| Tipos de missão (`MissionKind`) | 6 |
| Modelos de rádio (`RadioCatalog`) | 4 |
| Workflows CI/CD | 1 |

---

## Domínio de Gameplay (Extraído do Código)

### Mapas Disponíveis (`lib/models/flight_map.dart`)

| ID | Nome | Raio |
|---|---|---:|
| `distrito_urbano` | Distrito Urbano | 500m |
| `parque_florestal` | Parque Florestal | 550m |
| `canion_represa` | Cânion & Represa | 600m |
| `bando_industrial` | Complexo Industrial | 500m |
| `porto_costeiro` | Porto & Costa | 850m |
| `vale_alpino` | Vale Alpino | 800m |

### Rádios & Progressão de Alcance (`lib/models/radio.dart`)

| ID | Modelo | Alcance (Nv1 → Máx) |
|---|---|---:|
| `radio_starter_4ch` | Starter 4CH | 90m → 150m |
| `radio_sport_6ch` | Sport 6CH | 180m → 280m |
| `radio_crossfire_900` | Crossfire 900 | 340m → 520m |
| `radio_master_elrs` | Master ELRS | 600m → 950m |

### Missões, Ações e Obstáculos

- **`MissionKind`:** `waypointRoute`, `towerInspection`, `roofPrecisionLanding`, `noFlyPatrol`, `cargoDelivery`, `aerialFilming`
- **`CheckpointAction`:** `flyThrough`, `hover`, `land`, `pickupCargo`, `dropoffCargo`, `filmSubject`
- **`ObstacleType`:** `building`, `tree`, `tower`, `rock`, `dam`, `pillar`, `hangar`, `container`, `crane`, `ship`, `lighthouse`, `bridgeDeck`

---

## Arquitetura de Código (`lib/`)

### `lib/core/`

| Arquivo | Linhas | Classes / Enums Públicos |
|---|---:|---|
| [`lib/core/utils/geo_math.dart`](lib/core/utils/geo_math.dart) | 52 | `GeoMath` |

### `lib/engine/`

| Arquivo | Linhas | Classes / Enums Públicos |
|---|---:|---|
| [`lib/engine/flight_physics_engine.dart`](lib/engine/flight_physics_engine.dart) | 818 | `FlightPhysicsEngine` |

### `lib/models/`

| Arquivo | Linhas | Classes / Enums Públicos |
|---|---:|---|
| [`lib/models/blackbox_sample.dart`](lib/models/blackbox_sample.dart) | 146 | `BlackboxSample`, `BlackboxRecorder` |
| [`lib/models/control_settings.dart`](lib/models/control_settings.dart) | 435 | `AudioMixerSettings`, `VisualEffectsSettings`, `ControlSettings`, `enum StickMode` |
| [`lib/models/drone_profile.dart`](lib/models/drone_profile.dart) | 292 | `DroneTuning`, `DroneProfile`, `enum DroneProfileType` |
| [`lib/models/drone_state.dart`](lib/models/drone_state.dart) | 191 | `DroneState`, `enum FlightMode`, `enum CameraViewMode` |
| [`lib/models/flight_map.dart`](lib/models/flight_map.dart) | 761 | `MapPoi`, `NoFlyZone`, `PresetMission`, `FlightMap`, `enum PoiType`, `enum MapCategory` |
| [`lib/models/race_course.dart`](lib/models/race_course.dart) | 446 | `RaceGate`, `RaceCourse`, `enum CourseDifficulty`, `enum CourseDirection` |
| [`lib/models/radio.dart`](lib/models/radio.dart) | 500 | `RadioModel`, `RadioCatalog`, `RadioState`, `enum RadioCapability`, `enum RadioAntennaStyle` |
| [`lib/models/training_exercise.dart`](lib/models/training_exercise.dart) | 148 | `TrainingStickHint`, `TrainingExercise`, `enum TrainingExerciseId` |
| [`lib/models/waypoint.dart`](lib/models/waypoint.dart) | 29 | `Waypoint` |
| [`lib/models/weather_profile.dart`](lib/models/weather_profile.dart) | 297 | `WeatherProfile`, `enum WeatherPreset` |
| [`lib/models/workshop.dart`](lib/models/workshop.dart) | 625 | `DroneModel`, `WorkshopCatalog`, `WorkshopEconomy`, `WorkshopState`, `CoinRewardCalculator`, `enum DroneFrameType`, `enum RaceMedal` |
| [`lib/models/workshop_parts.dart`](lib/models/workshop_parts.dart) | 990 | `DecalStyle`, `MotorPart`, `PropellerPart`, `CameraPart`, `BatteryPart`, `GpsPart`, `WorkshopPartsCatalog`, `enum DecalPattern`, `enum CameraLensType` |
| [`lib/models/world_obstacle.dart`](lib/models/world_obstacle.dart) | 307 | `WaterZone`, `WorldObstacle`, `enum ObstacleType` |

### Raiz (`lib/`)

| Arquivo | Linhas | Classes / Enums Públicos |
|---|---:|---|
| [`lib/main.dart`](lib/main.dart) | 509 | `DroneSimulatorApp`, `FlightSimulatorScreen` |

### `lib/services/`

| Arquivo | Linhas | Classes / Enums Públicos |
|---|---:|---|
| [`lib/services/backup_service.dart`](lib/services/backup_service.dart) | 139 | `BackupPayload`, `BackupService` |
| [`lib/services/feedback_service.dart`](lib/services/feedback_service.dart) | 153 | `SimSoundEvent`, `FeedbackService`, `enum SimSoundKind` |
| [`lib/services/gamepad_service.dart`](lib/services/gamepad_service.dart) | 335 | `GamepadInputBridge` |
| [`lib/services/records_repository.dart`](lib/services/records_repository.dart) | 934 | `GhostFrame`, `GhostTrajectory`, `MapRecord`, `KeyValueStore`, `InMemoryKeyValueStore`, `MethodChannelKeyValueStore`, `RecordsRepository`, `enum MedalTier` |
| [`lib/services/remote_catalog_service.dart`](lib/services/remote_catalog_service.dart) | 305 | `RemoteCatalogPolicy`, `RemoteCatalogPayload`, `RemoteCatalogService` |

### `lib/simulation/`

| Arquivo | Linhas | Classes / Enums Públicos |
|---|---:|---|
| [`lib/simulation/flight_physics.dart`](lib/simulation/flight_physics.dart) | 12 | — |
| [`lib/simulation/freestyle_manager.dart`](lib/simulation/freestyle_manager.dart) | 423 | `FreestyleChallenge`, `FreestyleManager` |
| [`lib/simulation/geofence_validator.dart`](lib/simulation/geofence_validator.dart) | 184 | `GeofenceValidationResult`, `GeofenceValidator` |
| [`lib/simulation/mission_manager.dart`](lib/simulation/mission_manager.dart) | 1286 | `MissionCheckpoint`, `AerialMission`, `MissionManager`, `enum MissionKind`, `enum CheckpointAction`, `enum MissionStatus` |
| [`lib/simulation/mission_radio_evaluator.dart`](lib/simulation/mission_radio_evaluator.dart) | 375 | `MissionRadioAssessment`, `MissionRadioEvaluator` |
| [`lib/simulation/quadrotor_physics_6dof.dart`](lib/simulation/quadrotor_physics_6dof.dart) | 1230 | `AcroSettings`, `Vec3`, `Quat`, `DronePhysicsParams`, `PilotStickInput`, `PhysicsSnapshot`, `QuadrotorPhysicsEngine`, `enum FlightControlMode`, `enum AcroRatePreset` |
| [`lib/simulation/race_manager.dart`](lib/simulation/race_manager.dart) | 369 | `RaceManager`, `enum RaceStatus` |
| [`lib/simulation/simulator_controller.dart`](lib/simulation/simulator_controller.dart) | 3378 | `ReplayMarker`, `SimulatorController`, `enum SimulatorMode`, `enum AutoManeuverType`, `enum TimeOfDayPreset`, `enum SimulatorStatus` |
| [`lib/simulation/training_manager.dart`](lib/simulation/training_manager.dart) | 390 | `TrainingManager` |
| [`lib/simulation/world_generator.dart`](lib/simulation/world_generator.dart) | 1090 | `WorldGenerator`, `enum WorldScenario` |

### `lib/ui/`

| Arquivo | Linhas | Classes / Enums Públicos |
|---|---:|---|
| [`lib/ui/screens/home_menu_screen.dart`](lib/ui/screens/home_menu_screen.dart) | 2321 | `HomeMenuScreen` |
| [`lib/ui/screens/workshop_screen.dart`](lib/ui/screens/workshop_screen.dart) | 2276 | `WorkshopScreen` |

### `lib/widgets/`

| Arquivo | Linhas | Classes / Enums Públicos |
|---|---:|---|
| [`lib/widgets/blackbox_chart_widget.dart`](lib/widgets/blackbox_chart_widget.dart) | 301 | `BlackboxChartWidget` |
| [`lib/widgets/fpv_camera_view.dart`](lib/widgets/fpv_camera_view.dart) | 1045 | `FpvCameraProjector`, `FpvCameraView`, `FpvCameraPainter` |
| [`lib/widgets/fpv_lens_overlay.dart`](lib/widgets/fpv_lens_overlay.dart) | 152 | `FpvLensOverlay` |
| [`lib/widgets/fpv_osd_overlay.dart`](lib/widgets/fpv_osd_overlay.dart) | 907 | `FpvOsdMath`, `FpvOsdOverlay`, `FpvOsdPainter` |
| [`lib/widgets/game_hud_overlay.dart`](lib/widgets/game_hud_overlay.dart) | 1718 | `GameHudOverlay` |
| [`lib/widgets/gimbal_slider.dart`](lib/widgets/gimbal_slider.dart) | 243 | `GimbalSlider` |
| [`lib/widgets/map_settings_modal.dart`](lib/widgets/map_settings_modal.dart) | 1475 | `MapSettingsModal` |
| [`lib/widgets/mini_map_widget.dart`](lib/widgets/mini_map_widget.dart) | 1083 | `MiniMapWidget` |
| [`lib/widgets/minimap_pip.dart`](lib/widgets/minimap_pip.dart) | 241 | `MiniMapPip` |
| [`lib/widgets/pause_menu_overlay.dart`](lib/widgets/pause_menu_overlay.dart) | 427 | `PauseMenuOverlay` |
| [`lib/widgets/telemetry_hud.dart`](lib/widgets/telemetry_hud.dart) | 902 | `TelemetryHud`, `FlightActionButtons`, `enum HudActionsPlacement` |
| [`lib/widgets/training_overlay.dart`](lib/widgets/training_overlay.dart) | 328 | `TrainingOverlay` |
| [`lib/widgets/virtual_joystick.dart`](lib/widgets/virtual_joystick.dart) | 451 | `VirtualJoystick` |
| [`lib/widgets/workshop_3d_preview.dart`](lib/widgets/workshop_3d_preview.dart) | 1276 | `Workshop3dPreview` |
| [`lib/widgets/world_3d_view.dart`](lib/widgets/world_3d_view.dart) | 776 | `World3dView` |

---

## Cena 3D, Catálogo OTA & CI/CD

- **Cena 3D:** [`assets/scene3d/index.html`](assets/scene3d/index.html) (5387 linhas)
  - Bridge JS (`window.*`): `loadMapScenario`, `loadWorldObstacles`, `resetWorkshopCamera`, `setAudioMixer`, `setAudioSuspended`, `setDroneAppearance`, `setDroneModel`, `setLightingPreset`, `setVisualEffects`, `setWaterZones`, `setWeatherState`, `setWorkshopAutoRotate`, `setWorkshopPreviewMode`, `showMapBanner`, `triggerSoundEffect`, `triggerWaterSplash`, `updateDroneState`, `updateMissionState`, `updateMovingObstacles`, `updateRaceState`
- **Catálogo OTA:** [`catalog/workshop_catalog.json`](catalog/workshop_catalog.json)
- **Workflow CI:** [`.github/workflows/build_android.yml`](.github/workflows/build_android.yml)

---

## Suíte de Testes (`test/`)

| Arquivo de Teste | Linhas |
|---|---:|
| [`test/battery_gps_parts_test.dart`](test/battery_gps_parts_test.dart) | 588 |
| [`test/block1_improvements_test.dart`](test/block1_improvements_test.dart) | 413 |
| [`test/block2_gameplay_test.dart`](test/block2_gameplay_test.dart) | 429 |
| [`test/block3_controls_and_visuals_test.dart`](test/block3_controls_and_visuals_test.dart) | 434 |
| [`test/block4_modes_and_garage_test.dart`](test/block4_modes_and_garage_test.dart) | 711 |
| [`test/block6_controller_integration_test.dart`](test/block6_controller_integration_test.dart) | 188 |
| [`test/block6_foundation_test.dart`](test/block6_foundation_test.dart) | 178 |
| [`test/block6_hud_and_menus_test.dart`](test/block6_hud_and_menus_test.dart) | 248 |
| [`test/block6_models_and_services_test.dart`](test/block6_models_and_services_test.dart) | 539 |
| [`test/block6_physics_and_race_test.dart`](test/block6_physics_and_race_test.dart) | 281 |
| [`test/block6_services_and_widgets_test.dart`](test/block6_services_and_widgets_test.dart) | 478 |
| [`test/block6_ui_components_test.dart`](test/block6_ui_components_test.dart) | 244 |
| [`test/camera_mode_toggle_test.dart`](test/camera_mode_toggle_test.dart) | 165 |
| [`test/crash_physics_test.dart`](test/crash_physics_test.dart) | 134 |
| [`test/delivery_and_filming_missions_test.dart`](test/delivery_and_filming_missions_test.dart) | 291 |
| [`test/flight_map_test.dart`](test/flight_map_test.dart) | 84 |
| [`test/flight_physics_inertia_test.dart`](test/flight_physics_inertia_test.dart) | 87 |
| [`test/fpv_camera_physics_test.dart`](test/fpv_camera_physics_test.dart) | 190 |
| [`test/fpv_camera_view_test.dart`](test/fpv_camera_view_test.dart) | 345 |
| [`test/fpv_osd_and_gimbal_test.dart`](test/fpv_osd_and_gimbal_test.dart) | 336 |
| [`test/game_hud_test.dart`](test/game_hud_test.dart) | 130 |
| [`test/garage_workshop_radio_test.dart`](test/garage_workshop_radio_test.dart) | 821 |
| [`test/geofence_validator_test.dart`](test/geofence_validator_test.dart) | 107 |
| [`test/ground_map_projection_test.dart`](test/ground_map_projection_test.dart) | 217 |
| [`test/hud_layout_test.dart`](test/hud_layout_test.dart) | 78 |
| [`test/map_scenarios_test.dart`](test/map_scenarios_test.dart) | 61 |
| [`test/map_settings_test.dart`](test/map_settings_test.dart) | 242 |
| [`test/maps_and_scenarios_v2_test.dart`](test/maps_and_scenarios_v2_test.dart) | 244 |
| [`test/maps_missions_ui_test.dart`](test/maps_missions_ui_test.dart) | 253 |
| [`test/mini_map_widget_test.dart`](test/mini_map_widget_test.dart) | 127 |
| [`test/mission_radio_gate_test.dart`](test/mission_radio_gate_test.dart) | 271 |
| [`test/new_features_and_home_test.dart`](test/new_features_and_home_test.dart) | 372 |
| [`test/pilot_interface_test.dart`](test/pilot_interface_test.dart) | 286 |
| [`test/quadrotor_physics_6dof_test.dart`](test/quadrotor_physics_6dof_test.dart) | 180 |
| [`test/race_manager_test.dart`](test/race_manager_test.dart) | 158 |
| [`test/race_scene_and_acro_test.dart`](test/race_scene_and_acro_test.dart) | 65 |
| [`test/scene3d_asset_test.dart`](test/scene3d_asset_test.dart) | 67 |
| [`test/simulator_controller_test.dart`](test/simulator_controller_test.dart) | 120 |
| [`test/six_dof_integration_test.dart`](test/six_dof_integration_test.dart) | 119 |
| [`test/third_person_integration_test.dart`](test/third_person_integration_test.dart) | 149 |
| [`test/widget_test.dart`](test/widget_test.dart) | 97 |
| [`test/workshop_and_coins_test.dart`](test/workshop_and_coins_test.dart) | 595 |
| [`test/world_3d_view_test.dart`](test/world_3d_view_test.dart) | 95 |
| [`test/world_collision_test.dart`](test/world_collision_test.dart) | 159 |
