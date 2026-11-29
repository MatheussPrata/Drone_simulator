# Drone Simulator

Simulador de voo de drone em **Flutter** com cena 3D interativa em **WebView/Three.js**, física 6-DoF em tempo real, clima dinâmico, múltiplos modos de jogo, garagem/tuning, replay com Ghost e caixa-preta (Blackbox).

---

## Principais Recursos

### Renderização 3D (WebView / Three.js)
- Mundo 3D otimizado com `InstancedMesh` para prédios, árvores, postes e elementos urbanos/naturais.
- Iluminação dinâmica com ciclos **Dia**, **Pôr do Sol** e **Noite**, além de projeção de alvo de pouso no solo/telhado abaixo do drone.
- Superfícies de **água com efeito de splash**, **clima dinâmico** (Céu Limpo, Ventoso, Chuva, Neblina e Tempestade), **obstáculos móveis**, **rastros de voo** e camada opcional de **Lente FPV** (vinheta + interferência analógica).
- Câmeras **FPV** (com compensação de *uptilt* no OSD), **3ª Pessoa** e **Órbita**, além de minimapa com fallback vetorial offline.

### Física 6-DoF Realista
- Motor de dinâmica de corpo rígido 6-DoF (`QuadrotorPhysicsEngine`) com integração por `dt` real, quatérnios e modos **Estabilizado**, **Esportivo** e **Acro FPV**.
- **CCD (Continuous Collision Detection)** contra obstáculos estáticos e móveis, além de pouso e decolagem em telhados caminháveis.
- **Turbulência atmosférica** com vento variável por altitude, rajadas determinísticas e efeito de corredor/esteira entre prédios.
- **Bateria não linear** com queda de tensão (*voltage sag*), alertas e opções de falhas realistas (perda de GPS e RTH automático em bateria crítica).

### 6 Modos de Voo
1. **Voo Livre:** exploração aberta com câmera FPV/3ª pessoa, pouso em telhados, Geofence e zonas No-Fly (NFZ).
2. **Corrida de Portais (Gate Race):** circuitos de 10 portais com **semáforo de largada**, detecção real no plano orientado do portal, **respawn** no último portal e variações de **dificuldade** (`Fácil`, `Médio`, `Pro`) e **sentido** (`Padrão`, `Reverso`).
3. **Time Attack:** corrida contra o relógio com multiplicador de combo e precisão de passagem.
4. **Freestyle:** detecção de manobras (`POWER LOOP`, `SPLIT-S`, `INVERTED HANGTIME`, `UNDER BRIDGE`, `GAP THREAD`, etc.) e desafios por mapa.
5. **Missões Autônomas:** trabalho aéreo com piloto automático, inspeção de torres, pouso de precisão em telhados e patrulha evitando NFZs.
6. **Escola de Voo (Treino Guiado):** currículo progressivo com 5 exercícios (`Hover Estável`, `Curva Coordenada`, `Passagem de Portal`, `Flip em Modo Acro`, `Pouso em Telhado`) e indicador visual dos sticks alvo.

### Garagem, Replay, Ghost & Caixa Preta (Blackbox)
- **Garagem / Tuning:** personalização de cores de LED e braços 3D, FOV da câmera (`55°–105°`), multiplicador de peso e capacidade de bateria.
- **Replay Universal & Ghost:** reprodução de trajetórias com pausa, seek e controle de velocidade (`1.0x / 2.0x / 0.5x`), além de recordes, medalhas e **Ghost isolados por perfil, dificuldade e sentido**.
- **Caixa Preta (Blackbox):** gravação de telemetria (`Velocidade`, `Altitude`, `Throttle`, `Bateria` e `Tensão`) com gráfico compacto pós-voo (`BlackboxChartWidget`).

### Controles, Áudio & Backup
- **Controles:** suporte a **Modo 1**, **Modo 2** e **Modo 3**, inversão individual de eixos, escala/opacidade/deadzone dos joysticks, **joystick flutuante** (*touch-anywhere*), throttle livre no Acro, **Gamepad/HID Android** com detecção de conexão, calibração de centro e remapeamento de botões, além de atalhos de **teclado**.
- **Mixer de Áudio & Feedback:** mixer de 3 canais independentes (**Motores**, **Efeitos**, **Ambiente**), síntese procedural de hélices/vento e efeitos sonoros/hápticos (`ESC arm`, `countdown`, `gate clean/graze`, `low battery`, `water splash`, `crash`).
- **Backup / Export JSON:** exportação e importação validada (`BackupService`) de recordes, ghosts, `AcroSettings`, `DroneTuning` e `ControlSettings`.

---

## Como Rodar e Validar

### Pré-requisitos
- **Flutter SDK:** `>= 3.24.0` (Dart `>= 3.1.0 < 4.0.0`)
- Dispositivo ou emulador Android (orientação paisagem)

### Comandos
```bash
# Instalar dependências
flutter pub get

# Executar o app
flutter run

# Analisar conformidade estática
flutter analyze --no-fatal-infos --no-fatal-warnings

# Executar toda a suíte de testes
flutter test
```

---

## Estrutura de Pastas

```text
assets/
├── images/                          # Logo e banner do app
└── scene3d/
    └── index.html                   # Cena 3D Three.js, água, clima, obstáculos móveis e Web Audio

lib/
├── main.dart                        # Entrada do app e FlightSimulatorScreen (60 FPS sem rebuilds desnecessários)
├── engine/
│   └── flight_physics_engine.dart   # Estruturas auxiliares de física
├── models/
│   ├── blackbox_sample.dart         # Amostras e gravador da Caixa Preta (BlackboxRecorder)
│   ├── control_settings.dart        # StickMode (1/2/3), AudioMixerSettings, VisualEffectsSettings, ControlSettings
│   ├── drone_profile.dart           # Perfis de drone e DroneTuning da Garagem
│   ├── flight_map.dart              # Mapas, NFZs e missões predefinidas
│   ├── race_course.dart             # RaceGate, RaceCourse, CourseDifficulty e CourseDirection
│   ├── training_exercise.dart       # Currículo e dicas de stick da Escola de Voo
│   ├── weather_profile.dart         # WeatherPreset e modelagem de vento 3D/turbulência
│   └── world_obstacle.dart          # Obstáculos 3D, telhados caminháveis e elementos móveis
├── services/
│   ├── backup_service.dart          # Serialização e validação estrita de backup JSON
│   ├── feedback_service.dart        # Hápticos e fila de eventos sonoros (SFX)
│   ├── gamepad_service.dart         # Ponte Gamepad/HID Android + teclado, calibração e remapeamento
│   └── records_repository.dart      # Persistência local de recordes, ghosts, tuning e controles
├── simulation/
│   ├── flight_physics.dart          # Integração física auxiliar
│   ├── freestyle_manager.dart       # Detecção de manobras e desafios Freestyle
│   ├── geofence_validator.dart      # Validação de Geofence e NFZ
│   ├── mission_manager.dart         # Missões autônomas e checkpoints
│   ├── quadrotor_physics_6dof.dart  # Motor 6-DoF, quatérnios, AcroSettings e bateria
│   ├── race_manager.dart            # Corrida de portais, Time Attack e cruzamento de plano
│   ├── simulator_controller.dart    # Controlador principal, replay, clima e estados de voo
│   ├── training_manager.dart        # Progresso determinístico da Escola de Voo
│   └── world_generator.dart         # Geração determinística dos cenários 3D
├── ui/
│   └── screens/
│       └── home_menu_screen.dart    # Menu inicial, seleção de mapa/modo, Garagem e ajustes pré-voo
└── widgets/
    ├── blackbox_chart_widget.dart   # Gráfico de telemetria pós-voo
    ├── fpv_lens_overlay.dart        # Vinheta FPV, scanlines e indicador de sinal fraco
    ├── fpv_osd_overlay.dart         # OSD FPV compensado por uptilt
    ├── game_hud_overlay.dart        # HUD de corrida, freestyle, missões e controles de replay
    ├── map_settings_modal.dart      # Modal de ajustes em voo
    ├── mini_map_widget.dart         # Minimapa com tiles e fallback vetorial offline
    ├── pause_menu_overlay.dart      # Menu de pausa modal com controles rápidos e confirmações
    ├── telemetry_hud.dart           # Barra superior de telemetria e ações rápidas
    ├── training_overlay.dart        # HUD da Escola de Voo
    ├── virtual_joystick.dart        # Joystick analógico (fixo, flutuante, escala, deadzone e preview)
    └── world_3d_view.dart           # Ponte Flutter <-> WebView Three.js
```
