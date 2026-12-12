# Drone Simulator

## Estado Atual

### Concluído (Bloco 1)
- **Pouso e decolagem em telhados no motor 6-DoF ([simulator_controller.dart](lib/simulation/simulator_controller.dart)):**
  - Adicionado cálculo dinâmico da superfície caminhável abaixo do drone (`_computeGroundHeightAt` com `WorldObstacle.isWalkableRoof` e `coversPoint`), propagando `groundHeightM` real para `QuadrotorPhysicsEngine.step(...)`.
  - Expostos `currentGroundHeightM` e `altitudeAgl`.
  - Ajustados `armAndTakeoff()`, `land()`, `reset()`, `setPosition()`, `_buildStickInput()`, `_advanceStatusMachine()` e `_resolveWorldCollisions()` para suportar pouso suave, crash vertical e decolagem a partir do topo de prédios/galpões/represa sem ejeção lateral indevida nem perda de posição horizontal, preservando colisões laterais nas paredes.
- **Otimização de rebuilds a 60 FPS em `FlightSimulatorScreen` ([main.dart](lib/main.dart)):**
  - `_FlightSimulatorScreenState._onControllerTick()` agora só dispara `setState` quando `isMapPrimaryView` muda, eliminando rebuilds da tela raiz e dos `VirtualJoystick`s a cada frame de 16 ms.
- **Persistência e edição sincronizada de `AcroSettings`:**
  - `AcroSettings` ganhou `toJson`, `fromJson` (com `clamp` defensivo), `operator ==` e `hashCode` em [quadrotor_physics_6dof.dart](lib/simulation/quadrotor_physics_6dof.dart).
  - `RecordsRepository` persiste e restaura `AcroSettings` na chave `drone_simulator_acro_settings_v1` via `saveAcroSettings` e `loadAll()` ([records_repository.dart](lib/services/records_repository.dart)).
  - `SimulatorController`, `HomeMenuScreen` ([home_menu_screen.dart](lib/ui/screens/home_menu_screen.dart)) e `MapSettingsModal` ([map_settings_modal.dart](lib/widgets/map_settings_modal.dart)) sincronizam presets, `Expo`, `Uptilt FPV`, `Assistência de Horizonte` e `Curva Coordenada (Auto-Yaw)` entre pré-voo e em voo (com cabeçalho fixo no sheet da Home para caber em `640x360`).

### Concluído (Bloco 2)
- **Detecção real no plano orientado do portal (`Gate Race` & `Time Attack`):**
  - `RaceGate` ([race_course.dart](lib/models/race_course.dart)) expõe `planeNormal`, `signedPlaneDistance` e `inPlaneRadius` na convenção ENU (`0° = Norte`, `90° = Leste`).
  - `RaceManager` ([race_manager.dart](lib/simulation/race_manager.dart)) detecta cruzamento real de plano entre frames com interpolação linear (evitando falsos positivos paralelos e tunneling em alta velocidade), mantém fallback para teleporte direto no portal e calcula `lastGateAccuracy`.
  - Na cena 3D ([index.html](assets/scene3d/index.html)), `buildRaceGate` agrupa anel, halo e setas com rotação alinhada à orientação `yaw` ENU.
- **Novas manobras no `FreestyleManager` ([freestyle_manager.dart](lib/simulation/freestyle_manager.dart)):**
  - Adicionadas detecções de `POWER LOOP` (400 pts), `SPLIT-S` (380 pts, sem duplicar `DIVE RECOVERY`) e `INVERTED HANGTIME` (220 pts), além de `trickBreakdown` e passagem de `upWorldZ` e `horizontalSpeedMs` pelo `SimulatorController`.
  - Subtítulo do card Freestyle atualizado em [home_menu_screen.dart](lib/ui/screens/home_menu_screen.dart).
- **Replay pós-corrida reaproveitando `GhostFrame`:**
  - Adicionados `Quat.operator *` e `Quat.fromEuler` em [quadrotor_physics_6dof.dart](lib/simulation/quadrotor_physics_6dof.dart).
  - `SimulatorController` grava a trajetória de `gateRace` e `timeAttack` e oferece `startReplay()`, `toggleReplayPause()`, `seekReplay()`, `cycleReplaySpeed()` (`1.0x → 2.0x → 0.5x`), `restartReplay()` e `stopReplay()`, restaurando o modo de câmera ao sair.
  - `World3dView` ([world_3d_view.dart](lib/widgets/world_3d_view.dart)) silencia motores quando o replay está pausado e mantém o drone armado para renderização da câmera/quatérnio; `GameHudOverlay` ([game_hud_overlay.dart](lib/widgets/game_hud_overlay.dart)) exibe `ASSISTIR REPLAY` no card final e a barra `replay_controls_bar` sem overflow em `640x360`.
- **Validação:**
  - `flutter analyze --no-fatal-infos --no-fatal-warnings`: 0 erros/avisos.
  - `flutter test`: 165 testes passando (incluindo [block1_improvements_test.dart](test/block1_improvements_test.dart) e [block2_gameplay_test.dart](test/block2_gameplay_test.dart)).

### Concluído (Bloco 3)
- **Joystick flutuante (touch-anywhere) e throttle livre no Acro puro:**
  - `AcroSettings` ([quadrotor_physics_6dof.dart](lib/simulation/quadrotor_physics_6dof.dart)) recebeu `floatingJoysticks` e `manualAcroThrottle` (persistidos em JSON) e mapeamento contínuo `(0.04 + norm * 0.96)` em `FlightControlMode.acro`; `SimulatorController.setAcroPreset` ([simulator_controller.dart](lib/simulation/simulator_controller.dart)) preserva essas opções.
  - `VirtualJoystick` ([virtual_joystick.dart](lib/widgets/virtual_joystick.dart)) suporta `autoCenterY`, `floating`, `floatingWidth` e `floatingHeight` com indicador de retenção vertical no `_JoystickPainter`.
  - Switches sincronizados em [home_menu_screen.dart](lib/ui/screens/home_menu_screen.dart) (`acro_floating_sticks_switch`, `acro_manual_throttle_switch`) e [map_settings_modal.dart](lib/widgets/map_settings_modal.dart) (`modal_acro_floating_sticks_switch`, `modal_acro_manual_throttle_switch`), mantendo 0 rebuilds a 60 FPS no `FlightSimulatorScreen._onControllerTick()` ([main.dart](lib/main.dart)).
- **Suporte a Gamepad/HID Android e atalhos de teclado ([gamepad_service.dart](lib/services/gamepad_service.dart), [MainActivity.kt](android/app/src/main/kotlin/com/dronesim/drone_simulator/MainActivity.kt), [main.dart](lib/main.dart)):**
  - Canal nativo `com.dronesim.drone_simulator/gamepad` captura `onGenericMotionEvent` e `onKeyDown` e envia para `GamepadInputBridge` (deadzone `0.08`, mapeamento Modo 2 e ações de voo), além de suporte a teclado em `FlightSimulatorScreen`.
- **Alinhamento do OSD FPV com Uptilt ([fpv_osd_overlay.dart](lib/widgets/fpv_osd_overlay.dart)):**
  - `FpvOsdMath.effectiveCameraPitchDeg` compensa o pitch ladder e marcador de Home por `fpvUptiltDeg` no modo `acro`, adicionando leitura `AGL · V/S` e marcador direcional de borda (`_drawNextGateEdgeMarker`) para o próximo portal.
- **Projeção de pouso 3D e áudio procedural ([world_3d_view.dart](lib/widgets/world_3d_view.dart), [index.html](assets/scene3d/index.html)):**
  - Payload 3D envia `groundHeightM` para `landingMarkerGroup` / `updateLandingMarker()` projetar o alvo no solo/telhado abaixo do drone; `AudioEngine.updateMotors` adiciona camadas de ruído rosa/branco para hélices e vento.
- **Fallback vetorial offline no minimapa ([mini_map_widget.dart](lib/widgets/mini_map_widget.dart)):**
  - Suporte a `offlineVectorMode`, detecção automática via `TileLayer.errorTileCallback`, alternância manual (`btn_toggle_offline_vector`) e indicador `badge_offline_vector` com grade métrica e anéis de alcance, preservando camada única por tipo no `FlutterMap`.
- **Validação:**
  - `flutter analyze --no-fatal-infos --no-fatal-warnings`: 0 erros/avisos.
  - `flutter test`: 175 testes passando (incluindo [block3_controls_and_visuals_test.dart](test/block3_controls_and_visuals_test.dart)).

### Concluído (Bloco 4)
- **Modo Missões Autônomas / Trabalho Aéreo ([mission_manager.dart](lib/simulation/mission_manager.dart), [simulator_controller.dart](lib/simulation/simulator_controller.dart)):**
  - Adicionado `SimulatorMode.missions` com `AerialMission.forMap` (convertendo `PresetMission`/`Waypoint` do `FlightMap` além de `tower_inspection`, `roof_precision_landing` e `nfz_safe_patrol` evitando NFZs) e `MissionManager` (hover por checkpoint, pouso de precisão em telhado e falha imediata em invasão de NFZ/Geofence).
  - Piloto automático no `SimulatorController` com cálculo de altitude segura de cruzeiro (`_safeCruiseAltitudeTo`), transição suave para pouso em telhado e desengate automático ao comando manual (`setManualInput`), mantendo 0 rebuilds a 60 FPS no `FlightSimulatorScreen` e `VirtualJoystick` ([main.dart](lib/main.dart)).
  - Marcadores 3D (`window.updateMissionState` / `missionGroup`) e seta guia em [index.html](assets/scene3d/index.html) sincronizados via [world_3d_view.dart](lib/widgets/world_3d_view.dart); painel interativo `mission_panel` (`btn_mission_autopilot`) e `mission_failed_card` em [game_hud_overlay.dart](lib/widgets/game_hud_overlay.dart); botão `MISSÕES` em [telemetry_hud.dart](lib/widgets/telemetry_hud.dart); rota/checkpoints no minimapa mantendo camadas únicas ([mini_map_widget.dart](lib/widgets/mini_map_widget.dart)); seta de borda no OSD ([fpv_osd_overlay.dart](lib/widgets/fpv_osd_overlay.dart)) e suporte no reset do gamepad ([gamepad_service.dart](lib/services/gamepad_service.dart)).
- **Circuitos Variados ([race_course.dart](lib/models/race_course.dart), [race_manager.dart](lib/simulation/race_manager.dart)):**
  - Adicionados `CourseDifficulty` (`easy`, `medium`, `pro`) e `CourseDirection` (`standard`, `reverse`) em `RaceCourse.forMap`, com multiplicadores de pontuação/tempo no `RaceManager` e reconstrução 3D por `variantKey` no `World3dView`.
- **Freestyle 2.0 ([freestyle_manager.dart](lib/simulation/freestyle_manager.dart)):**
  - Adicionadas detecções de `UNDER BRIDGE` (360 pts) e `GAP THREAD` (320 pts) via cálculo geométrico em `SimulatorController._resolveWorldCollisions`, além de `FreestyleChallenge` por mapa com indicador `freestyle_challenge_pill` no `GameHudOverlay`.
- **Garagem / Tuning & Recorde/Ghost por Perfil ([drone_profile.dart](lib/models/drone_profile.dart), [quadrotor_physics_6dof.dart](lib/simulation/quadrotor_physics_6dof.dart), [records_repository.dart](lib/services/records_repository.dart)):**
  - Criada `DroneTuning` (cores LED/braços, FOV base 55°–105°, peso e bateria) aplicada em `QuadrotorPhysicsEngine.paramsForProfile`, persistida em `drone_simulator_tuning_v1` e aplicada ao 3D via `window.setDroneAppearance` e `baseFovDeg`.
  - `MapRecord` e `RecordsRepository` agora isolam recordes, medalhas e `GhostTrajectory` por perfil (`bestTimeForProfile`, `medalForProfile`, `ghostTrajectoryForProfile`, `ghostFramesByProfile`), além de persistir `completedMissions` e `freestyleChallengeCompleted`.
  - Menus pré-voo e em voo atualizados em [home_menu_screen.dart](lib/ui/screens/home_menu_screen.dart) e [map_settings_modal.dart](lib/widgets/map_settings_modal.dart) sem overflow em `640x360`.
- **Validação:**
  - `flutter analyze --no-fatal-infos --no-fatal-warnings`: `No issues found!`.
  - `flutter test`: **187 testes passando** (incluindo [block4_modes_and_garage_test.dart](test/block4_modes_and_garage_test.dart)).

### Concluído (Bloco 5 — Limpeza da árvore legada)
- Removidos `lib/ui/screens/simulator_screen.dart`, `lib/providers/simulation_provider.dart` e toda a pasta `lib/ui/widgets/` (shims de re-export + `telemetry_bar`, `artificial_horizon`, `virtual_joysticks` legados), que não eram usados pela tela ativa `FlightSimulatorScreen` ([main.dart](lib/main.dart)).
- Removida a dependência `flutter_riverpod` do [pubspec.yaml](pubspec.yaml) (usada apenas pela árvore legada).
- Mantido `lib/engine/flight_physics_engine.dart` (ainda usado por `lib/simulation/flight_physics.dart`, `SimulatorController` e testes).

### Concluído (Bloco 6 — Implementação completa de IDEIAS_MUDANCAS.md)
- **Fundação:** loop de física migrado para acumulador de `dt` real via `Stopwatch` (imune à oscilação de FPS do `Timer.periodic`), com pausa real de física/cronômetro.
- **Física:** CCD (*swept collision*) contra obstáculos estáticos/móveis, interação real com água (splash/afundamento/corte de motores), turbulência por altitude/corredor entre prédios e bateria não linear (*voltage sag* + aquecimento).
- **Gameplay:** semáforo `3-2-1-GO!`, respawn no último portal com penalidade, replay universal (Freestyle/Missões) com marcadores de manobras, ghost isolado por dificuldade/sentido, Escola de Voo (5 exercícios guiados), clima dinâmico + falhas realistas (GPS/RTH) e obstáculos móveis.
- **Gráficos 3D:** `THREE.InstancedMesh` para geometria repetida, ciclo Dia/Pôr do Sol/Noite com LEDs do drone e portais neon, Lente FPV (vinheta/interferência), rastros de hélices, loading e fallback de recarga do WebView.
- **Controles:** Modos 1/2/3, tamanho/opacidade/deadzone/inversão dos sticks, gamepad com calibração, remapeamento e indicador de conexão, Menu de Pausa e Caixa Preta (Blackbox) com gráfico pós-voo.
- **Áudio:** mixer de 3 canais (Motores/Efeitos/Ambiente), ciclo de vida com silenciamento em segundo plano, áudio contínuo ao trocar para o mapa e novos SFX (ESC, bateria, contagem, portal, crash).
- **Limpeza:** removidos `lib/widgets/map_canvas.dart` e `FlightMap.all`, adicionado backup/export-import JSON (`BackupService`) e `README.md` reescrito para o estado atual.
- **Validação:** `flutter analyze --no-fatal-infos --no-fatal-warnings`: `No issues found!`; `flutter test`: **238 testes passando**.

### Concluído (Logo e Ícones do App)
- Adicionados `assets/images/app_logo.png` e `assets/images/app_banner.png` e registrados em [pubspec.yaml](pubspec.yaml).
- Gerados os ícones `ic_launcher.png` em todas as densidades Android (`mipmap-mdpi` a `mipmap-xxxhdpi`).
- Integrada a logo no cabeçalho de `HomeMenuScreen` ([home_menu_screen.dart](lib/ui/screens/home_menu_screen.dart)).
- Validação: `flutter analyze --no-fatal-infos --no-fatal-warnings` (`No issues found!`) e `flutter test` (**187 testes passando**).

### Concluído (Oficina de Drones & Sistema de Moedas)
- **Catálogo de 8 modelos e economia (`lib/models/workshop.dart`):**
  - Criados `DroneFrameType` (`mini`, `cinewhoop`, `cinema`, `racer`, `freestyle`, `longrange`, `hexacopter`, `xclass`), `DroneModel`, `WorkshopCatalog` (8 modelos com preços de `0` a `2200` moedas e multiplicadores físicos), `WorkshopState` e `CoinRewardCalculator`.
  - Flag `WorkshopCatalog.kDefaultAllUnlocked = true` mantém **todos os drones liberados no momento** (modo preview), com toda a lógica de compra (`purchaseDroneModel`), saldo e bloqueio no **Modo Loja** (`allDronesUnlocked: false`) pronta e alternável pela própria Oficina ou código.
- **Persistência, Backup e Recompensas (`records_repository.dart`, `backup_service.dart`, `simulator_controller.dart`, `quadrotor_physics_6dof.dart`):**
  - Persistência em `drone_simulator_workshop_v1` e suporte retrocompatível no `BackupService`.
  - Recompensas em moedas integradas em `Gate Race`, `Time Attack`, `Freestyle` (com bônus de desafio), `Missões` (1ª conclusão vs repetição) e `Escola de Voo` (1ª conclusão por exercício).
  - Multiplicadores de massa, empuxo e bateria de cada modelo aplicados no motor 6-DoF (`paramsForProfile`).
- **3D distinto e UI da Oficina (`assets/scene3d/index.html`, `world_3d_view.dart`, `workshop_screen.dart`, `home_menu_screen.dart`, `map_settings_modal.dart`, `game_hud_overlay.dart`):**
  - 8 geometrias 3D distintas no Three.js (incluindo `cinewhoop` com dutos protetores, `freestyle` com LiPo/action cam, `longrange` com mastro GPS e `hexacopter` com 6 braços/motores/hélices/LEDs) e trilhas sincronizadas dinamicamente.
  - Nova tela `WorkshopScreen` (responsiva em `640x360`) com catálogo, barras de atributos, abas `MODELO`/`TUNING`, saldo de moedas e alternância `TODOS LIBERADOS` ↔ `MODO LOJA`, integrada na Home (`home_coins_badge`, `btn_workshop`), no modal em voo e no card final do HUD (`hud_coins_earned_badge`).
- **Validação:** `flutter analyze --no-fatal-infos --no-fatal-warnings`: `No issues found!`; `flutter test`: **252 testes passando** (incluindo [workshop_and_coins_test.dart](test/workshop_and_coins_test.dart)).

### Concluído (Oficina & Garagem 3D Unificada, Peças/Adesivos, Rádios com Progressão e Catálogo Online (OTA))
- **Oficina & Garagem 3D unificada em 5 abas ([workshop_screen.dart](lib/ui/screens/workshop_screen.dart), [workshop_3d_preview.dart](lib/widgets/workshop_3d_preview.dart), [index.html](assets/scene3d/index.html)):**
  - `WorkshopScreen` reorganizada em `MODELO`, `VISUAL`, `PEÇAS`, `RÁDIO` e `TUNING`, com saldo de moedas, compra/equipamento e preview 3D interativo (`Workshop3dPreview`) via Three.js para drone ou rádio, incluindo auto-rotação, reset de câmera e fallback em `CustomPainter` para testes/sem WebView.
  - Cena 3D ganhou `window.setWorkshopPreviewMode`, `window.setWorkshopAutoRotate` e `window.resetWorkshopCamera`, texturas procedurais de adesivos, malha dedicada de rádio (`buildRadioMesh` com antena, sticks e nível de upgrade) e envio do payload de peças/câmera/adesivo para o drone.
- **Peças e adesivos ([workshop_parts.dart](lib/models/workshop_parts.dart), [drone_profile.dart](lib/models/drone_profile.dart), [quadrotor_physics_6dof.dart](lib/simulation/quadrotor_physics_6dof.dart)):**
  - Criados `MotorPart`, `PropellerPart`, `CameraPart` e `DecalStyle`, com `WorkshopPartsCatalog` (4 motores, 4 hélices, 4 câmeras e 7 adesivos, preços e peças gratuitas) e `applyOverrides`/`resetToDefaults`.
  - `DroneTuning` expandido com `decalId`, `motorPartId`, `propellerPartId`, `cameraPartId` e cores próprias, persistido por modelo; `paramsForProfile` aplica empuxo, consumo, massa, estabilidade e peso extra de câmera ao motor 6-DoF.
- **Rádios com progressão e funções reais ([radio.dart](lib/models/radio.dart), [simulator_controller.dart](lib/simulation/simulator_controller.dart), [records_repository.dart](lib/services/records_repository.dart)):**
  - Criados `RadioModel`/`RadioCatalog` (4 rádios com tier, preço, alcance, penetração, latência e `RadioCapability`) e `RadioState` (posse, seleção e upgrades com teto `maxUpgradeLevel`), com compra, equipamento e melhoria de antena persistidos globalmente.
  - `SimulatorController` calcula RSSI por distância/obstáculos, ativa failsafe de rádio com RTH ou pouso e recuperação ao restabelecer sinal, além de `triggerAutoManeuver` (flip, barrel roll e power flip com cooldown/altitude mínima), `toggleDualRates` e `toggleAutoHover` conforme as capacidades do rádio.
  - OSD FPV (`osd_radio_status`) e HUD (`hud_radio_signal_badge`/`hud_radio_actions_bar`) exibem sinal, alcance, failsafe e botões de manobras/turbo/hover, respeitando `640x360`.
- **Persistência híbrida, backup e catálogo online OTA ([records_repository.dart](lib/services/records_repository.dart), [remote_catalog_service.dart](lib/services/remote_catalog_service.dart), [catalog/workshop_catalog.json](catalog/workshop_catalog.json)):**
  - Tuning isolado por drone e rádio global sobrevivem ao reload e ao `BackupService` (schema 1), com retrocompatibilidade para JSONs antigos/vazios.
  - `RemoteCatalogService` baixa um catálogo versionado (`catalogVersion`, política `defaultAllUnlocked`, drones, peças e rádios), aplica overrides em runtime com fallback seguro para rede/JSON inválidos e mantém cache local reaplicado na Home; a Oficina expõe `workshop_sync_catalog_btn` para sincronização manual.
- **Validação:** `flutter analyze --no-fatal-infos --no-fatal-warnings`: `No issues found!`; `flutter test`: **274 testes passando** (incluindo [garage_workshop_radio_test.dart](test/garage_workshop_radio_test.dart)).

### Concluído (Builds Normal e Desenvolvedor — Moedas Infinitas por Flag)
- **Separação de builds (`lib/models/workshop.dart`, `lib/services/records_repository.dart`, `.github/workflows/build_android.yml`):**
  - `WorkshopEconomy.kDefaultInfiniteCoins` lê `bool.fromEnvironment('INFINITE_COINS', defaultValue: false)`: build normal usa economia real (`false`) e build desenvolvedor (`--dart-define=INFINITE_COINS=true`) ativa dinheiro infinito (`🪙 ∞`).
  - `HomeMenuScreen` e `SimulatorController` inicializam `RecordsRepository(infiniteCoins: WorkshopEconomy.kDefaultInfiniteCoins)`, impedindo vazamento de estado salvo ao alternar entre o APK Normal e o APK Dev no mesmo dispositivo.
  - Workflow `Build Android APK & AAB` gera e envia 2 APKs distintos (`release-apks` = `drone_simulator-normal.apk` e `release-apk-dev` = `drone_simulator-dev.apk`) além do AAB normal (`release-aab`).
- **UI (`home_menu_screen.dart`, `workshop_screen.dart`, `map_settings_modal.dart`):** saldo exibido via `coinsLabel` (`🪙 ∞` no APK Dev e saldo numérico no APK Normal); checagens de compra usam `canAfford`.
- **Validação:** `flutter analyze --no-fatal-infos --no-fatal-warnings`: `No issues found!`; `flutter test`: **281 testes passando** (incluindo testes de sobreposição Normal↔Dev em [workshop_and_coins_test.dart](test/workshop_and_coins_test.dart)).

### Concluído (Oficina — Peças de Bateria e Módulo de GPS)
- **Modelos e catálogo ([workshop_parts.dart](lib/models/workshop_parts.dart), [drone_profile.dart](lib/models/drone_profile.dart)):**
  - Criados `BatteryPart` (capacidade, descarga, massa, células, escala e estilo visual) e `GpsPart` (precisão, estabilidade, rejeição de vento, resistência a falhas, confiabilidade de RTH, massa e estilo de antena).
  - `WorkshopPartsCatalog` ganhou 4 baterias e 4 módulos de GPS (stock, racing, heavy, Li-Ion / integrado, cerâmico, torre e RTK), com `batteryById`/`gpsModuleById`, `applyOverrides`/reset e inclusão em `allParts`, preços e peças gratuitas.
  - `DroneTuning` recebeu `batteryPartId`/`gpsPartId`, persistidos por modelo com retrocompatibilidade (`battery_stock_3s`/`gps_basic`), igualdade/hash e backup.
- **Funcional no voo ([quadrotor_physics_6dof.dart](lib/simulation/quadrotor_physics_6dof.dart), [simulator_controller.dart](lib/simulation/simulator_controller.dart)):**
  - Física aplica massa extra e capacidade efetiva (`capacidade/descarga`) da bateria, além do amortecimento extra do GPS; peças stock mantêm os parâmetros originais.
  - `SimulatorController` expõe `activeBatteryPart`/`activeGpsPart`, aplica rejeição de vento do GPS, reduz turbulência, calcula severidade determinística de falha e permite RTH com GPS perdido quando `rthReliability >= 0.85`.
- **Visual na Oficina e em jogo ([workshop_screen.dart](lib/ui/screens/workshop_screen.dart), [workshop_3d_preview.dart](lib/widgets/workshop_3d_preview.dart), [world_3d_view.dart](lib/widgets/world_3d_view.dart), [index.html](assets/scene3d/index.html)):**
  - Aba `PEÇAS` com seções `BATERIAS` e `MÓDULOS DE GPS`, cards de compra/equipamento, chips de resumo no preview e atributos de velocidade/agilidade/autonomia/estabilidade recalculados; indicadores também no [map_settings_modal.dart](lib/widgets/map_settings_modal.dart).
  - Three.js ganhou `addBatteryModule`/`addGpsModule` com estilos próprios (compact_lipo, race_pack, heavy_6s, liion_cells / integrated, ceramic_fin, mast_puck, rtk_dual), montagem por tipo de frame e atualização via `setDroneAppearance`; o `CustomPainter` de fallback desenha bateria e GPS sem WebView.
  - Payload de aparência enviado tanto pelo preview 3D da Oficina quanto pelo `World3dView` em jogo, mantendo o drone visualmente atualizado.
- **Catálogo OTA ([catalog/workshop_catalog.json](catalog/workshop_catalog.json), [remote_catalog_service.dart](lib/services/remote_catalog_service.dart)):** `batteries` e `gpsModules` incluídos no schema/versionamento e aplicados em runtime com fallback seguro.
- **Validação:** `flutter analyze --no-fatal-infos --no-fatal-warnings`: `No issues found!`; `flutter test`: **299 testes passando** (incluindo [battery_gps_parts_test.dart](test/battery_gps_parts_test.dart)).

### Concluído (Novos Mapas, Missões de Entrega/Filmagem, Gate de Rádio & Skill de Mapeamento)
- **6 Mapas Especializados e Física de `baseHeight` ([flight_map.dart](lib/models/flight_map.dart), [world_obstacle.dart](lib/models/world_obstacle.dart), [world_generator.dart](lib/simulation/world_generator.dart), [race_course.dart](lib/models/race_course.dart), [freestyle_manager.dart](lib/simulation/freestyle_manager.dart)):**
  - Adicionados `MapCategory`, `recommendedModes` e `badgeText`; 3 mapas clássicos preservados e expandidos (`distrito_urbano` 500m, `parque_florestal` 550m, `canion_represa` 600m) + 3 novos mapas especializados: `bando_industrial` (Complexo Industrial 500m · Bando FPV), `porto_costeiro` (Porto & Costa 850m · Long Range) e `vale_alpino` (Vale Alpino 800m · Panorâmico).
  - `ObstacleType` ganhou `container`, `crane`, `ship`, `lighthouse` e `bridgeDeck`; `WorldObstacle` ganhou `baseHeight` permitindo voo livre por baixo de pontes/pórticos e pouso caminhável no topo (`ship`, `container`, `bridgeDeck`).
  - Circuitos `RaceCourse` e desafios `FreestyleChallenge` adicionados para os 3 novos cenários.
- **Missões de Entrega A→B, Filmagem Aérea (`REC`) e Gate de Alcance do Rádio ([mission_radio_evaluator.dart](lib/simulation/mission_radio_evaluator.dart), [mission_manager.dart](lib/simulation/mission_manager.dart), [quadrotor_physics_6dof.dart](lib/simulation/quadrotor_physics_6dof.dart), [simulator_controller.dart](lib/simulation/simulator_controller.dart), [workshop.dart](lib/models/workshop.dart)):**
  - `MissionRadioEvaluator` avalia distância 3D + obstáculos em linha de visada (LOS) com `obstaclePenetration` do rádio equipado, bloqueando missões fora de cobertura e indicando o rádio recomendado.
  - `MissionKind.cargoDelivery` implementa coleta no Ponto A, aumento dinâmico da massa do drone na física 6-DoF (`updatePayloadMassKg`), validação de pouso suave no Ponto B (falha se impacto > `maxDropoffSpeedMs`) e recompensa progressiva por tier/carga.
  - `MissionKind.aerialFilming` implementa gravação `REC` com verificação real de enquadramento pelo `headingRad` do drone apontando para `(subjectX, subjectY, subjectZ)` e dicas direcionais (`framingHint`).
- **Cena 3D, UI, HUD e Minimapa ([index.html](assets/scene3d/index.html), [world_3d_view.dart](lib/widgets/world_3d_view.dart), [home_menu_screen.dart](lib/ui/screens/home_menu_screen.dart), [map_settings_modal.dart](lib/widgets/map_settings_modal.dart), [game_hud_overlay.dart](lib/widgets/game_hud_overlay.dart), [mini_map_widget.dart](lib/widgets/mini_map_widget.dart)):**
  - Three.js renderiza `container`, `crane`, `ship` (com heliponto `H`), `lighthouse`, `bridgeDeck` (com vão livre), pacote 3D suspenso sob o drone (`cargoPackageGroup`), zonas A/B e feixe luminoso no alvo de filmagem.
  - Home com filtros de foco (`Todos`/`Voo Livre`/`FPV`/`Missões`), cards dos 6 mapas e bloqueio de missões com cadeado + atalho `MELHORAR RÁDIO`; HUD com badge de carga/descida e indicador cinematográfico `● REC XX%`; minimapa com círculo de alcance do rádio mantendo `CircleLayer` única e marcadores `A`/`B`/`REC`.
- **Mapeamento Vivo do Projeto ([PROJECT_MAP.md](PROJECT_MAP.md), [.agents/skills/project-map-sync/SKILL.md](.agents/skills/project-map-sync/SKILL.md)):**
  - Criados o documento `PROJECT_MAP.md` na raiz e a skill `project-map-sync` (com script Python `update_project_map.py`) para manter o mapeamento do repositório sempre atualizado após novas alterações.
- **Validação:** `flutter analyze --no-fatal-infos --no-fatal-warnings`: `No issues found!`; `flutter test`: **324 testes passando** (incluindo [maps_and_scenarios_v2_test.dart](test/maps_and_scenarios_v2_test.dart), [mission_radio_gate_test.dart](test/mission_radio_gate_test.dart), [delivery_and_filming_missions_test.dart](test/delivery_and_filming_missions_test.dart) e [maps_missions_ui_test.dart](test/maps_missions_ui_test.dart)).

### Concluído (Melhorias Profissionais — Fases 1 a 4)
- **Fase 1 — Correção de água e colisores 3D ([world_obstacle.dart](lib/models/world_obstacle.dart), [world_generator.dart](lib/simulation/world_generator.dart), [world_3d_view.dart](lib/widgets/world_3d_view.dart), [index.html](assets/scene3d/index.html)):** alinhamento entre a planta de colisão e a malha rendereizada (incluindo `baseHeight`, topo caminhável e vãos livres), zonas de água sincronizadas via `setWaterZones` com splash/afundamento/corte de motores e partículas 3D coerentes com `inWater`.
- **Fase 2 — Blindagem de economia/OTA + Modo Loja ([workshop.dart](lib/models/workshop.dart), [remote_catalog_service.dart](lib/services/remote_catalog_service.dart), [records_repository.dart](lib/services/records_repository.dart)):** validação defensiva de catálogo remoto (`catalogVersion`, `defaultAllUnlocked`, drones/peças/rádios) com fallback seguro, saneamento de estado persistido e alternância estável `TODOS LIBERADOS` ↔ **Modo Loja** (`allDronesUnlocked: false`), sem quebrar retrocompatibilidade ou backup.
- **Fase 3 — Fonte única de mundo/ciclo no WebView ([world_generator.dart](lib/simulation/world_generator.dart), [simulator_controller.dart](lib/simulation/simulator_controller.dart), [world_3d_view.dart](lib/widgets/world_3d_view.dart), [time_of_day_preset.dart](lib/models/time_of_day_preset.dart), [index.html](assets/scene3d/index.html)):** `WorldGenerator` como fonte da verdade única para colisão e cena, mapa/cenário carregado apenas quando o `id` muda (`_loadedScenarioId`) e ciclo Dia/Pôr do Sol/Noite sincronizado por `setLightingPreset`, eliminando duplicação e dessincronização entre física e 3D.
- **Fase 4 — Física CCD 3D, slerp e câmera profissional ([quadrotor_physics_6dof.dart](lib/simulation/quadrotor_physics_6dof.dart), [fpv_camera_view.dart](lib/widgets/fpv_camera_view.dart), [world_3d_view.dart](lib/widgets/world_3d_view.dart), [index.html](assets/scene3d/index.html)):** CCD (*swept collision*) contra obstáculos estáticos/móveis, interpolação de orientação por `Quat.slerp`, modo de câmera `orbit` (`orbitAngleDeg`/`orbitDistanceM`), FOV efetivo com limites 55°–115° e compensação de `fpvUptiltDeg` no FPV Acro.
- **Fase 4 — Sessões de modo e conteúdo ([game_mode_session.dart](lib/simulation/game_mode_session.dart), [mission_manager.dart](lib/simulation/mission_manager.dart), [freestyle_manager.dart](lib/simulation/freestyle_manager.dart), [training_manager.dart](lib/simulation/training_manager.dart), [simulator_controller.dart](lib/simulation/simulator_controller.dart)):** `GameModeSession`/`GameModeSessionFactory` padronizam Voo Livre, Gate Race, Time Attack, Freestyle, Missões e Escola de Voo, mantendo missões autônomas, manobras Freestyle e treino guiado isolados e testáveis.
- **Fase 4 — Desempenho e áudio ([simulator_controller.dart](lib/simulation/simulator_controller.dart), [game_hud_overlay.dart](lib/widgets/game_hud_overlay.dart), [world_3d_view.dart](lib/widgets/world_3d_view.dart), [index.html](assets/scene3d/index.html)):** coalescência de notificações de subpassos de física em um rebuild por frame, `RepaintBoundary` nos painéis do HUD, bridge em lote (`applyFrameState` com race/missão/obstáculos/sons no mesmo payload, guarda `_isSending`) e pool de voz WebAudio (`maxVoices`/`reserveVoice`) para limitar efeitos simultâneos.
- **Fase 4 — UX e acessibilidade ([app_theme.dart](lib/ui/theme/app_theme.dart), [records_repository.dart](lib/services/records_repository.dart), [unified_settings_sheet.dart](lib/widgets/unified_settings_sheet.dart), [home_menu_screen.dart](lib/ui/screens/home_menu_screen.dart), [main.dart](lib/main.dart)):** `AppTheme`/`AppColors`/`AppTypography` centralizam tokens visuais, `SessionPreferences` persiste último modo/mapa/configurações e onboarding, `UnifiedSettingsSheet` unifica ajustes pré-voo/em voo, com `Semantics` nos controles principais e `PopScope` para saída segura da tela de voo.
- **Validação:** `flutter analyze --no-fatal-infos --no-fatal-warnings`: aprovado sem erros (`0 erros`, apenas 14 infos não bloqueantes); `flutter test`: **390 testes passando** (`All tests passed!`).

### Concluído (Fase 1 — Núcleo de Progressão & Persistência)
- **Modelo puro da campanha ([campaign_progression.dart](lib/models/campaign_progression.dart)):**
  - `UnlockRequirement` com 4 tipos (`alwaysUnlocked`, `missionCompleted`, `totalStars`, `pilotLevel`), `isSatisfiedBy` (respeitando posse prévia e `devUnlockAll`), descrição PT-BR (`describeRequirement`) e round-trip JSON.
  - `CampaignReward` (moedas, XP, conteúdos liberados e itens concedidos), `CampaignChapter` (ordem, mapa, missões, requisito, recompensa e conteúdo obrigatório) e `CampaignContentUnlock`/`CampaignContentKind` para 38 conteúdos (6 mapas, 4 rádios, 8 drones e 20 peças).
  - `PilotProgress` com XP, estrelas por missão, missões concluídas e conteúdos liberados: `level`/`rankTitle` (7 níveis com limiares 0/150/350/600/900/1250/1600), `xpToNextLevel`, `totalStars`, `recordMissionCompletion` (preserva a melhor nota), `applyReward`, `copyWith` e `toJson`/`fromJson` com saneamento de dados corrompidos.
  - `CampaignCatalog` com 5 capítulos ordenados (`cap1_distrito_urbano` … `cap5_vale_alpino`), 7 missões, `missionCoins = 120` e `missionXp = 40`, além dos requisitos de desbloqueio por missão, estrelas acumuladas ou nível de piloto.
  - Validação anti-soft-lock `validateBalance()`/`balanceIssues()` simulando o pior caso (1 estrela por missão): confere ordem, dependências entre capítulos, moedas suficientes, mapas/conteúdo obrigatório acessível e limites globais de estrelas e nível.
- **Persistência do piloto e migração de saves v1 ([records_repository.dart](lib/services/records_repository.dart)):**
  - Nova chave `drone_simulator_pilot_progress_v1` com `pilotProgress`/`savePilotProgress` e leitura tolerante a JSON corrompido em `loadAll()`.
  - `recordCampaignMissionResult(...)` soma XP e estrelas (mantendo a melhor nota), registra a missão como concluída, libera `newlyUnlockedIds`/`grantedItemIds` e entrega drones, peças e rádios na Oficina via `_grantOwnedContent` sem cobrar moedas.
  - Consultas `isMapUnlockedInCampaign`, `isDroneUnlockedInCampaign`, `isPartUnlockedInCampaign` e `isRadioUnlockedInCampaign`, em que conteúdo já possesso nunca é bloqueado.
  - `_migratePilotProgressFromExistingSave()` converte estrelas e missões dos recordes por mapa em progresso de campanha e registra drones, peças e rádios já comprados como liberados, persistindo o resultado — aplicada em `loadAll()` e também na importação de backups v1.
- **Backup com schema v2 retrocompatível ([backup_service.dart](lib/services/backup_service.dart)):**
  - `BackupPayload.currentSchemaVersion = 2` com `minimumSupportedSchemaVersion = 1`; as novas exportações incluem o bloco `pilotProgress`.
  - `BackupService.decode` aceita v1 (sem `pilotProgress`) e v2, rejeitando schema ausente, não inteiro ou fora da faixa 1–2 com mensagens em `FormatException`; `encode` exige a versão corrente.
- **Testes ([campaign_progression_test.dart](test/campaign_progression_test.dart)):**
  - **24 testes** em 5 grupos: balanceamento do catálogo, `UnlockRequirement`, `PilotProgress`, migração automática de saves v1 (`loadAll()` e `importBackupJson()` de backup v1) e `recordCampaignMissionResult` (replays acumulando XP e preservando a melhor nota; `missionId` vazio não altera o progresso).
  - Contagem estática da suíte: **418 testes** no total; a suíte não foi executada nesta rodada.

### Regra de Manutenção do Mapa do Projeto
- Sempre que concluir alterações relevantes de código, execute `python3 .agents/skills/project-map-sync/scripts/update_project_map.py` (skill `project-map-sync`) antes do commit para manter `PROJECT_MAP.md` atualizado.

### Próximo Passo Pendente
- Validar visualmente os 3 novos mapas (Complexo Industrial, Porto & Costa e Vale Alpino) e as missões de Entrega A→B / Filmagem em dispositivo Android real; quando desejar gerar os APKs (Normal e Dev), basta solicitar.

### Ajustes Recentes (HUD em Voo — Centro Desobstruído)
- **Painéis de modo reposicionados e compactados ([game_hud_overlay.dart](lib/widgets/game_hud_overlay.dart)):** `race_panel`, `freestyle_challenge_pill` e `mission_panel` agora abrem em `top: 48` com `FittedBox(scaleDown)` e largura limitada (310/340 px em telas `>= 740`, 200/204 px em `640x360`), alinhados à direita em telas largas e à esquerda em telas compactas, liberando o centro da tela; alertas/replay descem para `top: 94` e o padding do `race_panel` foi reduzido.
- **Bússola compactada ([fpv_osd_overlay.dart](lib/widgets/fpv_osd_overlay.dart)):** fita superior reduzida para `220x26` em `top: 48`, `2.8 px/°`, e o texto `AGL · V/S` foi deslocado para `cy + 24`, reduzindo a obstrução central.
- **Margem lateral da telemetria ([telemetry_hud.dart](lib/widgets/telemetry_hud.dart)):** barra superior ganhou `margin horizontal: 10` e padding `14x6` para respirar nas bordas.

### Concluído (Fases 2 a 5 — Campanha, Aba de Missões, Bloqueios, Contratos Diários & OTA)
- **Fase 2 — Objetivos Componíveis & Catálogo JSON ([mission_objective.dart](lib/models/mission_objective.dart), [campaign_v1.json](assets/missions/campaign_v1.json), [mission_catalog_service.dart](lib/services/mission_catalog_service.dart), [simulator_controller.dart](lib/simulation/simulator_controller.dart)):**
  - Criados `MissionObjectiveType` (8 blocos componíveis), `MissionObjective` (`toCheckpoint()`) e `CampaignMissionDef` (`starsForTime()`, `toAerialMission()`).
  - Catálogo `assets/missions/campaign_v1.json` registrado em `pubspec.yaml` e carregado via `MissionCatalogService`; `SimulatorController._handleMissionFinished` credita XP, estrelas, `unlockedIds` e `grantedItemIds` via `RecordsRepository.recordCampaignMissionResult`.
- **Fase 3 — Aba Campanha & Missões na Home ([campaign_missions_tab.dart](lib/ui/widgets/campaign_missions_tab.dart), [home_menu_screen.dart](lib/ui/screens/home_menu_screen.dart)):**
  - `HomeMenuScreen` ganhou alternância compacta `CAMPANHA ★X` | `VOO LIVRE` no cabeçalho (sem perda de altura em `640x360`), e `CampaignMissionsTab` exibe progresso do piloto (nível/patente/XP/estrelas), os 5 capítulos, estrelas, recompensas exclusivas e lançamento de missões.
- **Fase 4 — Portões de Desbloqueio na Oficina & Mapas ([workshop_screen.dart](lib/ui/screens/workshop_screen.dart), [home_menu_screen.dart](lib/ui/screens/home_menu_screen.dart)):**
  - `WorkshopScreen` bloqueia compra de drones, peças e rádios ainda não liberados na campanha (exibindo o requisito em `🔒` e preservando posse prévia/`devUnlockAll`), e os cards de mapa em `VOO LIVRE` exibem cadeado quando bloqueados.
- **Fase 5 — Contratos Diários & OTA de Missões ([daily_contract_generator.dart](lib/simulation/daily_contract_generator.dart), [remote_catalog_service.dart](lib/services/remote_catalog_service.dart)):**
  - `DailyContractGenerator.generateForDate` gera contrato diário determinístico por data (`YYYYMMDD`) e mapas desbloqueados, exibido na aba Campanha; `RemoteCatalogPayload` passa a aceitar `campaignMissions` via OTA.
- **Validação:** `flutter analyze --no-fatal-infos --no-fatal-warnings` sem erros; **426 testes passando** (incluindo [mission_catalog_and_objectives_test.dart](test/mission_catalog_and_objectives_test.dart) e [campaign_ui_and_contracts_test.dart](test/campaign_ui_and_contracts_test.dart)).

### Concluído (Gráficos PBR, Relevo 3D, Mapas Vivos & Versão Web)
- **Relevo 3D determinístico sincronizado ([terrain_elevation.dart](lib/simulation/terrain_elevation.dart), [world_generator.dart](lib/simulation/world_generator.dart), [simulator_controller.dart](lib/simulation/simulator_controller.dart)):**
  - `TerrainElevation` (`heightAt`, `heightAtByName`, `solidGroundHeightAt`) modela o relevo dos 6 cenários (`WorldScenario`) com planície segura no Home (`r <= 28 m`), pistas/docas niveladas, bacias submersas negativas sob `forest_pond`, `canyon_reservoir`, `harbor_bay` e `alpine_lake` e colinas/mesas/picos externos sincronizados com a malha 3D.
  - `SimulatorController._computeGroundHeightAt` calcula pouso/colisão a partir de `TerrainElevation.solidGroundHeightAt` mantendo precedência de telhados caminháveis; `_resolveWorldCollisions` assenta árvores e rochas estáticas no relevo positivo.
- **Upgrade gráfico PBR e Mapas Vivos ([index.html](assets/scene3d/index.html)):**
  - Pipeline PBR com `THREE.sRGBEncoding`, anisotropia máxima, `rimFillLight` e IBL procedural (`THREE.PMREMGenerator` via `updateSkyEnvironmentMap`), `skyDome` em shader GLSL (gradiente atmosférico, sol/lua e estrelas noturnas) e 30 nuvens 3D móveis (`cloudsGroup`).
  - Terreno esculpido `2200×2200` (`150×150` segmentos) em `rebuildTerrainMesh(scenario)` com `vertexColors` por bioma/inclinação/altitude e 6 texturas procedurais `2048×2048` + `bumpMap` `1024×1024`; água em `ShaderMaterial` GLSL animado (`waterUniforms`) com ondas, Fresnel, brilho solar e espuma costeira.
  - Fachadas arquitetônicas `512×512` com bump/emissivo em 4 estilos, fundações estendidas, copas orgânicas em múltiplas camadas, folhagem/rochas instanciadas (`scatterGroundClutter`) e elementos vivos animados (carros/ônibus urbanos, semáforos, biruta `windsockPivot`, fogueira/cabana, mesas e cachoeira animada no cânion, vapor nas 4 chaminés e vagões industriais, farol rotativo e veleiros no porto, teleférico alpino e bandos de pássaros).
- **Versão Flutter Web & publicação ao vivo ([web/](web/index.html), [scene3d_web_bridge_web.dart](lib/widgets/scene3d_web_bridge_web.dart), [platform_key_value_store_web.dart](lib/services/platform_key_value_store_web.dart), [catalog_http_client_web.dart](lib/services/catalog_http_client_web.dart), [records_repository.dart](lib/services/records_repository.dart), [main.dart](lib/main.dart)):**
  - `Scene3dWebController` carrega `assets/scene3d/index.html` em `<iframe>` same-origin com bridge `postMessage` (`droneSimCall`/`droneSimReady`), órbita/zoom por mouse/toque na Oficina, desbloqueio automático de Web Audio no primeiro gesto e dica dispensável de atalhos de teclado no desktop Web.
  - Persistência Web via `window.localStorage`, HTTP Web para catálogo OTA e flag `--dart-define=DEV_UNLOCK_ALL=true` combinada com `INFINITE_COINS=true` para teste imediato de todos os 6 mapas e 8 drones em `https://pratadev.duckdns.org/drone/` (servido pelo nginx a partir de `/var/www/drone/`).
- **Validação ([terrain_and_web_graphics_test.dart](test/terrain_and_web_graphics_test.dart)):** `node --check` sem erros; `flutter analyze` com `No issues found!`; **433 testes passando** (limpos os 11 infos de lint pré-existentes); `flutter build web --release` concluído e endpoints HTTPS verificados com `HTTP 200`/`301` via `curl`.

### Concluído (Tradução Completa da UI e Telas de Configuração para Português do Brasil)
- **Telas de configuração ([unified_settings_sheet.dart](lib/widgets/unified_settings_sheet.dart), [map_settings_modal.dart](lib/widgets/map_settings_modal.dart), [home_menu_screen.dart](lib/ui/screens/home_menu_screen.dart), [control_settings.dart](lib/models/control_settings.dart)):** traduzidos presets Acro (`Suave`, `Padrão`, `Estilo Livre`, `Acro Puro`), rótulos de alavancas/eixos (`Acelerador`, `Guinada`, `Arfagem`, `Rolagem`), `Zona Morta`, `Taxa Máx.`, `Exponencial`, `Inclinação FPV`, `Alavancas Flutuantes`, `Fantasma`, `Contra o Tempo`, `Estilo Livre Acro`, `Esporte` e descrições do `StickMode`, preservando apenas siglas universais (`FPV`, `GPS`, `RTH`, `FOV`, `Acro`, `LEDs`, `JSON`).
- **HUD de voo, OSD, Caixa Preta e controles ([main.dart](lib/main.dart), [telemetry_hud.dart](lib/widgets/telemetry_hud.dart), [game_hud_overlay.dart](lib/widgets/game_hud_overlay.dart), [fpv_osd_overlay.dart](lib/widgets/fpv_osd_overlay.dart), [blackbox_chart_widget.dart](lib/widgets/blackbox_chart_widget.dart), [virtual_joystick.dart](lib/widgets/virtual_joystick.dart)):** traduzidos rótulos dos joysticks virtuais, alertas de zona proibida e cerca virtual, botões de ação/manobras (`BASE`, `Reiniciar`, `GIRO`, `ROLAR`, `GIRO+`, `TURBO LIG.`, `PAIRAR`, `VAI!`, `REVER VOO`, `AUTO LIG./DESL.`), alertas do OSD (`SEM SINAL`, `SINAL FRACO`, `SEGURANÇA`, `SOLO`) e painel `CAIXA PRETA`.
- **Oficina, peças, mapas, Escola de Voo e catálogo OTA ([workshop_screen.dart](lib/ui/screens/workshop_screen.dart), [workshop.dart](lib/models/workshop.dart), [workshop_parts.dart](lib/models/workshop_parts.dart), [campaign_progression.dart](lib/models/campaign_progression.dart), [flight_map.dart](lib/models/flight_map.dart), [training_exercise.dart](lib/models/training_exercise.dart), [training_manager.dart](lib/simulation/training_manager.dart), [simulator_controller.dart](lib/simulation/simulator_controller.dart), [geofence_validator.dart](lib/simulation/geofence_validator.dart), [mission_manager.dart](lib/simulation/mission_manager.dart), [workshop_catalog.json](catalog/workshop_catalog.json)):** traduzidas aba `AJUSTES`, capacidades de rádio, nomes/categorias de peças, portais/badges dos mapas e instruções da Escola de Voo.
- **Validação:** `flutter analyze --no-fatal-infos --no-fatal-warnings`: `No issues found!`; testes unitários e de widget atualizados e passando.
