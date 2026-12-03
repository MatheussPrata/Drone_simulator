# Mapeamento do Projeto — Drone Simulator

> Gerado automaticamente pela skill `project-map-sync` em **2026-12-03 23:31 UTC**.
> Para atualizar após mudanças no código, execute: `python3 .agents/skills/project-map-sync/scripts/update_project_map.py`

## Visão Geral Quantitativa

| Métrica | Valor |
|---|---:|
| Arquivos Dart em `lib/` | 68 (40,593 linhas) |
| Cena 3D (`assets/scene3d/index.html`) | 7,134 linhas |
| Arquivos de teste em `test/` | 48 (15,043 linhas) |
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
| [`lib/models/campaign_progression.dart`](lib/models/campaign_progression.dart) | 1511 | `UnlockRequirement`, `CampaignReward`, `CampaignChapter`, `PilotProgress`, `CampaignContentUnlock`, `CampaignBalanceIssue`, `CampaignCatalog`, `enum UnlockRequirementType`, `enum CampaignContentKind` |
| [`lib/models/control_settings.dart`](lib/models/control_settings.dart) | 435 | `AudioMixerSettings`, `VisualEffectsSettings`, `ControlSettings`, `enum StickMode` |
| [`lib/models/drone_profile.dart`](lib/models/drone_profile.dart) | 292 | `DroneTuning`, `DroneProfile`, `enum DroneProfileType` |
| [`lib/models/drone_state.dart`](lib/models/drone_state.dart) | 191 | `DroneState`, `enum FlightMode`, `enum CameraViewMode` |
| [`lib/models/flight_map.dart`](lib/models/flight_map.dart) | 756 | `MapPoi`, `NoFlyZone`, `PresetMission`, `FlightMap`, `enum PoiType`, `enum MapCategory` |
| [`lib/models/mission_objective.dart`](lib/models/mission_objective.dart) | 334 | `MissionObjective`, `CampaignMissionDef`, `enum MissionObjectiveType` |
| [`lib/models/race_course.dart`](lib/models/race_course.dart) | 446 | `RaceGate`, `RaceCourse`, `enum CourseDifficulty`, `enum CourseDirection` |
| [`lib/models/radio.dart`](lib/models/radio.dart) | 500 | `RadioModel`, `RadioCatalog`, `RadioState`, `enum RadioCapability`, `enum RadioAntennaStyle` |
| [`lib/models/time_of_day_preset.dart`](lib/models/time_of_day_preset.dart) | 17 | `enum TimeOfDayPreset` |
| [`lib/models/training_exercise.dart`](lib/models/training_exercise.dart) | 148 | `TrainingStickHint`, `TrainingExercise`, `enum TrainingExerciseId` |
| [`lib/models/waypoint.dart`](lib/models/waypoint.dart) | 29 | `Waypoint` |
| [`lib/models/weather_profile.dart`](lib/models/weather_profile.dart) | 297 | `WeatherProfile`, `enum WeatherPreset` |
| [`lib/models/workshop.dart`](lib/models/workshop.dart) | 719 | `DroneModel`, `DroneStats`, `DroneStatsCalculator`, `WorkshopCatalog`, `WorkshopEconomy`, `WorkshopState`, `CoinRewardCalculator`, `enum DroneFrameType`, `enum RaceMedal` |
| [`lib/models/workshop_parts.dart`](lib/models/workshop_parts.dart) | 990 | `DecalStyle`, `MotorPart`, `PropellerPart`, `CameraPart`, `BatteryPart`, `GpsPart`, `WorkshopPartsCatalog`, `enum DecalPattern`, `enum CameraLensType` |
| [`lib/models/world_obstacle.dart`](lib/models/world_obstacle.dart) | 316 | `WaterZone`, `WorldObstacle`, `enum ObstacleType` |

### Raiz (`lib/`)

| Arquivo | Linhas | Classes / Enums Públicos |
|---|---:|---|
| [`lib/main.dart`](lib/main.dart) | 635 | `DroneSimulatorApp`, `FlightSimulatorScreen` |

### `lib/services/`

| Arquivo | Linhas | Classes / Enums Públicos |
|---|---:|---|
| [`lib/services/backup_service.dart`](lib/services/backup_service.dart) | 152 | `BackupPayload`, `BackupService` |
| [`lib/services/catalog_http_client.dart`](lib/services/catalog_http_client.dart) | 2 | — |
| [`lib/services/catalog_http_client_io.dart`](lib/services/catalog_http_client_io.dart) | 20 | — |
| [`lib/services/catalog_http_client_web.dart`](lib/services/catalog_http_client_web.dart) | 16 | — |
| [`lib/services/feedback_service.dart`](lib/services/feedback_service.dart) | 153 | `SimSoundEvent`, `FeedbackService`, `enum SimSoundKind` |
| [`lib/services/gamepad_service.dart`](lib/services/gamepad_service.dart) | 335 | `GamepadInputBridge` |
| [`lib/services/key_value_store.dart`](lib/services/key_value_store.dart) | 47 | `KeyValueStore`, `InMemoryKeyValueStore`, `MethodChannelKeyValueStore` |
| [`lib/services/mission_catalog_service.dart`](lib/services/mission_catalog_service.dart) | 108 | `MissionCatalogService` |
| [`lib/services/platform_key_value_store.dart`](lib/services/platform_key_value_store.dart) | 2 | — |
| [`lib/services/platform_key_value_store_stub.dart`](lib/services/platform_key_value_store_stub.dart) | 4 | — |
| [`lib/services/platform_key_value_store_web.dart`](lib/services/platform_key_value_store_web.dart) | 33 | `WebLocalStorageKeyValueStore` |
| [`lib/services/records_repository.dart`](lib/services/records_repository.dart) | 1410 | `SessionPreferences`, `GhostFrame`, `GhostTrajectory`, `MapRecord`, `RecordsRepository`, `enum MedalTier` |
| [`lib/services/remote_catalog_service.dart`](lib/services/remote_catalog_service.dart) | 492 | `RemoteCatalogPolicy`, `RemoteCatalogPayload`, `RemoteCatalogService` |

### `lib/simulation/`

| Arquivo | Linhas | Classes / Enums Públicos |
|---|---:|---|
| [`lib/simulation/daily_contract_generator.dart`](lib/simulation/daily_contract_generator.dart) | 133 | `DailyContract`, `DailyContractGenerator` |
| [`lib/simulation/flight_physics.dart`](lib/simulation/flight_physics.dart) | 12 | — |
| [`lib/simulation/freestyle_manager.dart`](lib/simulation/freestyle_manager.dart) | 482 | `FreestyleChallenge`, `FreestyleManager` |
| [`lib/simulation/game_mode_session.dart`](lib/simulation/game_mode_session.dart) | 239 | `GameModeSession`, `GameModeSessionAdapter`, `FreeFlightSession`, `GateRaceSession`, `TimeAttackSession`, `FreestyleSession`, `MissionSession`, `TrainingSession`, `GameModeSessionFactory`, `enum SimulatorMode` |
| [`lib/simulation/geofence_validator.dart`](lib/simulation/geofence_validator.dart) | 184 | `GeofenceValidationResult`, `GeofenceValidator` |
| [`lib/simulation/mission_manager.dart`](lib/simulation/mission_manager.dart) | 1371 | `MissionCheckpoint`, `AerialMission`, `MissionManager`, `enum MissionKind`, `enum CheckpointAction`, `enum MissionStatus` |
| [`lib/simulation/mission_radio_evaluator.dart`](lib/simulation/mission_radio_evaluator.dart) | 426 | `MissionRadioAssessment`, `MissionRadioEvaluator`, `MissionEligibilityService` |
| [`lib/simulation/quadrotor_physics_6dof.dart`](lib/simulation/quadrotor_physics_6dof.dart) | 1295 | `AcroSettings`, `Vec3`, `Quat`, `DronePhysicsParams`, `PilotStickInput`, `PhysicsSnapshot`, `QuadrotorPhysicsEngine`, `enum FlightControlMode`, `enum AcroRatePreset` |
| [`lib/simulation/race_manager.dart`](lib/simulation/race_manager.dart) | 377 | `RaceManager`, `enum RaceStatus` |
| [`lib/simulation/simulator_controller.dart`](lib/simulation/simulator_controller.dart) | 3811 | `ReplayMarker`, `SimulatorController`, `enum AutoManeuverType`, `enum SimulatorStatus` |
| [`lib/simulation/terrain_elevation.dart`](lib/simulation/terrain_elevation.dart) | 294 | `TerrainElevation`, `enum WorldScenario` |
| [`lib/simulation/training_manager.dart`](lib/simulation/training_manager.dart) | 414 | `TrainingManager` |
| [`lib/simulation/world_generator.dart`](lib/simulation/world_generator.dart) | 1185 | `WorldGenerator` |

### `lib/ui/`

| Arquivo | Linhas | Classes / Enums Públicos |
|---|---:|---|
| [`lib/ui/screens/home_menu_screen.dart`](lib/ui/screens/home_menu_screen.dart) | 2781 | `HomeMenuScreen`, `enum HomeSectionTab` |
| [`lib/ui/screens/workshop_screen.dart`](lib/ui/screens/workshop_screen.dart) | 2388 | `WorkshopScreen` |
| [`lib/ui/theme/app_theme.dart`](lib/ui/theme/app_theme.dart) | 116 | `AppColors`, `AppTypography`, `AppTheme` |
| [`lib/ui/widgets/campaign_missions_tab.dart`](lib/ui/widgets/campaign_missions_tab.dart) | 694 | `CampaignMissionsTab` |

### `lib/widgets/`

| Arquivo | Linhas | Classes / Enums Públicos |
|---|---:|---|
| [`lib/widgets/blackbox_chart_widget.dart`](lib/widgets/blackbox_chart_widget.dart) | 301 | `BlackboxChartWidget` |
| [`lib/widgets/fpv_camera_view.dart`](lib/widgets/fpv_camera_view.dart) | 1240 | `FpvCameraProjector`, `FpvCameraView`, `FpvCameraPainter` |
| [`lib/widgets/fpv_lens_overlay.dart`](lib/widgets/fpv_lens_overlay.dart) | 156 | `FpvLensOverlay` |
| [`lib/widgets/fpv_osd_overlay.dart`](lib/widgets/fpv_osd_overlay.dart) | 942 | `FpvOsdMath`, `FpvOsdOverlay`, `FpvOsdPainter` |
| [`lib/widgets/game_hud_overlay.dart`](lib/widgets/game_hud_overlay.dart) | 1784 | `GameHudOverlay` |
| [`lib/widgets/gimbal_slider.dart`](lib/widgets/gimbal_slider.dart) | 243 | `GimbalSlider` |
| [`lib/widgets/map_settings_modal.dart`](lib/widgets/map_settings_modal.dart) | 1498 | `MapSettingsModal` |
| [`lib/widgets/mini_map_widget.dart`](lib/widgets/mini_map_widget.dart) | 1206 | `MiniMapWidget` |
| [`lib/widgets/minimap_pip.dart`](lib/widgets/minimap_pip.dart) | 241 | `MiniMapPip` |
| [`lib/widgets/pause_menu_overlay.dart`](lib/widgets/pause_menu_overlay.dart) | 443 | `PauseMenuOverlay` |
| [`lib/widgets/scene3d_web_bridge.dart`](lib/widgets/scene3d_web_bridge.dart) | 2 | — |
| [`lib/widgets/scene3d_web_bridge_stub.dart`](lib/widgets/scene3d_web_bridge_stub.dart) | 31 | `Scene3dWebController`, `Scene3dWebView` |
| [`lib/widgets/scene3d_web_bridge_web.dart`](lib/widgets/scene3d_web_bridge_web.dart) | 184 | `Scene3dWebController`, `Scene3dWebView` |
| [`lib/widgets/telemetry_hud.dart`](lib/widgets/telemetry_hud.dart) | 942 | `TelemetryHud`, `FlightActionButtons`, `enum HudActionsPlacement` |
| [`lib/widgets/training_overlay.dart`](lib/widgets/training_overlay.dart) | 328 | `TrainingOverlay` |
| [`lib/widgets/unified_settings_sheet.dart`](lib/widgets/unified_settings_sheet.dart) | 761 | `UnifiedSettingsSheet` |
| [`lib/widgets/virtual_joystick.dart`](lib/widgets/virtual_joystick.dart) | 467 | `VirtualJoystick` |
| [`lib/widgets/workshop_3d_preview.dart`](lib/widgets/workshop_3d_preview.dart) | 1360 | `Workshop3dPreview` |
| [`lib/widgets/world_3d_view.dart`](lib/widgets/world_3d_view.dart) | 856 | `World3dView` |

---

## Cena 3D, Catálogo OTA & CI/CD

- **Cena 3D:** [`assets/scene3d/index.html`](assets/scene3d/index.html) (7134 linhas)
  - Bridge JS (`window.*`): `applyFrameState`, `loadMapScenario`, `loadWorldObstacles`, `resetWorkshopCamera`, `setAudioMixer`, `setAudioSuspended`, `setDroneAppearance`, `setDroneModel`, `setLightingPreset`, `setRenderingPaused`, `setVisualEffects`, `setWaterZones`, `setWeatherState`, `setWorkshopAutoRotate`, `setWorkshopPreviewMode`, `showMapBanner`, `triggerSoundEffect`, `triggerWaterSplash`, `updateDroneState`, `updateMissionState`, `updateMovingObstacles`, `updateRaceState`
- **Catálogo OTA:** [`catalog/workshop_catalog.json`](catalog/workshop_catalog.json)
- **Workflow CI:** [`.github/workflows/build_android.yml`](.github/workflows/build_android.yml)

---

## Suíte de Testes (`test/`)

| Arquivo de Teste | Linhas |
|---|---:|
| [`test/battery_gps_parts_test.dart`](test/battery_gps_parts_test.dart) | 608 |
| [`test/block1_improvements_test.dart`](test/block1_improvements_test.dart) | 413 |
| [`test/block2_gameplay_test.dart`](test/block2_gameplay_test.dart) | 437 |
| [`test/block3_controls_and_visuals_test.dart`](test/block3_controls_and_visuals_test.dart) | 434 |
| [`test/block4_modes_and_garage_test.dart`](test/block4_modes_and_garage_test.dart) | 953 |
| [`test/block6_controller_integration_test.dart`](test/block6_controller_integration_test.dart) | 188 |
| [`test/block6_foundation_test.dart`](test/block6_foundation_test.dart) | 178 |
| [`test/block6_hud_and_menus_test.dart`](test/block6_hud_and_menus_test.dart) | 413 |
| [`test/block6_models_and_services_test.dart`](test/block6_models_and_services_test.dart) | 567 |
| [`test/block6_physics_and_race_test.dart`](test/block6_physics_and_race_test.dart) | 281 |
| [`test/block6_services_and_widgets_test.dart`](test/block6_services_and_widgets_test.dart) | 601 |
| [`test/block6_ui_components_test.dart`](test/block6_ui_components_test.dart) | 244 |
| [`test/camera_mode_toggle_test.dart`](test/camera_mode_toggle_test.dart) | 214 |
| [`test/campaign_progression_test.dart`](test/campaign_progression_test.dart) | 691 |
| [`test/campaign_ui_and_contracts_test.dart`](test/campaign_ui_and_contracts_test.dart) | 183 |
| [`test/crash_physics_test.dart`](test/crash_physics_test.dart) | 134 |
| [`test/delivery_and_filming_missions_test.dart`](test/delivery_and_filming_missions_test.dart) | 291 |
| [`test/flight_map_test.dart`](test/flight_map_test.dart) | 84 |
| [`test/flight_physics_inertia_test.dart`](test/flight_physics_inertia_test.dart) | 87 |
| [`test/fpv_camera_physics_test.dart`](test/fpv_camera_physics_test.dart) | 190 |
| [`test/fpv_camera_view_test.dart`](test/fpv_camera_view_test.dart) | 502 |
| [`test/fpv_osd_and_gimbal_test.dart`](test/fpv_osd_and_gimbal_test.dart) | 336 |
| [`test/game_hud_test.dart`](test/game_hud_test.dart) | 130 |
| [`test/garage_workshop_radio_test.dart`](test/garage_workshop_radio_test.dart) | 991 |
| [`test/geofence_validator_test.dart`](test/geofence_validator_test.dart) | 107 |
| [`test/ground_map_projection_test.dart`](test/ground_map_projection_test.dart) | 217 |
| [`test/hud_layout_test.dart`](test/hud_layout_test.dart) | 190 |
| [`test/map_scenarios_test.dart`](test/map_scenarios_test.dart) | 61 |
| [`test/map_settings_test.dart`](test/map_settings_test.dart) | 242 |
| [`test/maps_and_scenarios_v2_test.dart`](test/maps_and_scenarios_v2_test.dart) | 281 |
| [`test/maps_missions_ui_test.dart`](test/maps_missions_ui_test.dart) | 253 |
| [`test/mini_map_widget_test.dart`](test/mini_map_widget_test.dart) | 127 |
| [`test/mission_catalog_and_objectives_test.dart`](test/mission_catalog_and_objectives_test.dart) | 171 |
| [`test/mission_radio_gate_test.dart`](test/mission_radio_gate_test.dart) | 454 |
| [`test/new_features_and_home_test.dart`](test/new_features_and_home_test.dart) | 591 |
| [`test/pilot_interface_test.dart`](test/pilot_interface_test.dart) | 286 |
| [`test/quadrotor_physics_6dof_test.dart`](test/quadrotor_physics_6dof_test.dart) | 262 |
| [`test/race_manager_test.dart`](test/race_manager_test.dart) | 233 |
| [`test/race_scene_and_acro_test.dart`](test/race_scene_and_acro_test.dart) | 65 |
| [`test/scene3d_asset_test.dart`](test/scene3d_asset_test.dart) | 159 |
| [`test/simulator_controller_test.dart`](test/simulator_controller_test.dart) | 162 |
| [`test/six_dof_integration_test.dart`](test/six_dof_integration_test.dart) | 119 |
| [`test/terrain_and_web_graphics_test.dart`](test/terrain_and_web_graphics_test.dart) | 245 |
| [`test/third_person_integration_test.dart`](test/third_person_integration_test.dart) | 149 |
| [`test/widget_test.dart`](test/widget_test.dart) | 97 |
| [`test/workshop_and_coins_test.dart`](test/workshop_and_coins_test.dart) | 803 |
| [`test/world_3d_view_test.dart`](test/world_3d_view_test.dart) | 178 |
| [`test/world_collision_test.dart`](test/world_collision_test.dart) | 441 |
