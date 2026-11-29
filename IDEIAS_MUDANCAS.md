# Ideias de Mudanças — Drone Simulator

Documento de brainstorming e backlog futuro com base no estado atual do projeto (após conclusão dos Blocos 1–5).

---

## 1. Gameplay e Progressão

- **Largada com semáforo + recuperação de portal na corrida** (`lib/simulation/race_manager.dart`):
  - Contagem regressiva `3-2-1-GO!` com LEDs e áudio.
  - Penalidade de tempo ao perder/pular um portal e opção de **respawn no último portal** (em vez de encerrar a corrida no primeiro crash).
- **Replay universal (Freestyle e Missões)** (`lib/simulation/simulator_controller.dart`):
  - Estender a gravação e o player de replay para **Freestyle** (com marcação das manobras na linha do tempo) e **Missões**.
  - Salvar o melhor ghost por variação de dificuldade e sentido do circuito.
- **Modo Escola de Voo / Treino Guiado**:
  - Sequência curta de exercícios interativos (hover estável, curva coordenada, passagem de portal, flip/roll no Acro, pouso em telhado) com feedback visual dos sticks na tela.
- **Clima dinâmico e falhas opcionais ("Modo Realista")**:
  - Rajadas de vento por altitude e corredores entre prédios, chuva/neblina reduzindo visibilidade.
  - Falhas simuladas opcionais: perda de sinal GPS (forçando modo manual), bateria crítica com RTH automático ou queda de potência.
- **Obstáculos móveis e tráfego**:
  - Veículos, barcos, guindastes ou outros drones patrulhando o cenário 3D, trazendo dinamismo para Missões e Freestyle.

---

## 2. Física e Realismo

- **Colisão contínua (CCD / swept collision)** (`lib/simulation/simulator_controller.dart`):
  - Testar o segmento `posAnterior -> posAtual` para evitar *tunneling* em alta velocidade (~110 km/h) contra paredes e estruturas finas.
- **Interação real com água** (`assets/scene3d/index.html`, `lib/simulation/simulator_controller.dart`):
  - Detecção de zona aquática com efeito de splash/afundamento e corte de motores ao tocar a superfície (em vez de tratar `z = 0` como solo rígido).
- **Turbulência de esteira e bateria mais realista**:
  - Rajadas perto de bordas de prédios e represa.
  - Curva de descarga não linear (queda acentuada de tensão abaixo de 20% + aquecimento em aceleração máxima contínua).
- **Relógio com acumulador (`dt` real)** (`lib/simulation/simulator_controller.dart`):
  - Substituir o passo fixo assumido no `Timer.periodic(16ms)` por acumulador baseado em `Stopwatch`, evitando câmera lenta ou aceleração indevida quando o frame rate oscila no Android.

---

## 3. Gráficos 3D e Performance

- **Instancing no Three.js (`THREE.InstancedMesh`)** (`assets/scene3d/index.html`):
  - Agrupar árvores, postes, janelas e blocos repetidos em `InstancedMesh` para reduzir *draw calls* e estabilizar 60 FPS em dispositivos intermediários.
- **Efeitos visuais FPV e iluminação**:
  - Ciclo **Dia / Pôr do Sol / Noite** com luzes nos prédios, LEDs do drone iluminando o entorno e portais neon destacados à noite.
  - Efeito opcional de **lente FPV** (vinheta sutil, micro-interferência analógica/sinal fraco por distância ou obstrução, partículas de vento).
  - Rastro (*trail*) colorido nas pontas dos braços/hélices durante manobras de Freestyle e no Ghost.
- **Loading e fallback elegante no `World3dView`** (`lib/widgets/world_3d_view.dart`):
  - Indicador de carregamento enquanto o WebView/Three.js inicializa e tela de fallback com botão de recarregar caso o WebView falhe.

---

## 4. Controles e UX/UI

- **Menu de Pausa em voo** (`lib/main.dart`, `lib/widgets/game_hud_overlay.dart`):
  - Pausar física e cronômetro de verdade, permitir ajustes de controles/áudio/gráficos sem perder a sessão e pedir confirmação antes de sair ou resetar.
- **Customização avançada de controles** (`lib/widgets/virtual_joystick.dart`, `lib/services/gamepad_service.dart`):
  - Escolha entre **Modo 1, Modo 2 e Modo 3** de sticks.
  - Ajuste de tamanho/opacidade dos joysticks, deadzone, inversão de eixos e **remapeamento/calibração de gamepad** com indicador visual de controle conectado.
- **Telemetria / Caixa Preta (Blackbox)**:
  - Gráfico pós-voo com velocidade máxima, altitude, throttle e consumo de bateria ao longo do voo ou da volta.

---

## 5. Áudio e Imersão

- **Mixer de áudio e ciclo de vida** (`assets/scene3d/index.html`, `lib/main.dart`):
  - Controles separados de volume (**Motores**, **Efeitos/HUD**, **Ambiente**) e silenciamento automático em segundo plano.
  - Manter o áudio ativo mesmo ao alternar para a visualização principal do mapa.
  - Novos efeitos sonoros e padrões hápticos distintos: **bipe de ESC ao armar**, alerta de bateria baixa, contagem regressiva de corrida, passagem limpa vs raspão no portal e impacto/crash.

---

## 6. Engenharia e Limpeza

- **Limpeza de código legado e documentação**:
  - Avaliar remoção de `lib/widgets/map_canvas.dart` (código legado fora da tela ativa) e `FlightMap.all` vazio (`lib/models/flight_map.dart`).
  - Atualizar o `README.md` para refletir o estado atual do app (3D, 5 modos, física 6-DoF, garagem, replay, gamepad).
- **Backup/Export de dados e perfis** (`lib/services/records_repository.dart`):
  - Exportar e importar JSON com recordes, tuning da garagem e configurações de Acro.

---

## Sugestões de Próximos Blocos (Bloco 6)

1. **Pacote Imersão & Visual 3D**: modo Dia/Pôr do Sol/Noite + `InstancedMesh` (ganho de FPS) + rastro de hélices + interferência FPV por distância/obstáculo + água com física real.
2. **Pacote Corrida & Freestyle Pro**: semáforo `3-2-1-GO!`, respawn no último portal, replay universal (Freestyle + Missões), ghost por dificuldade/sentido e gráfico Blackbox pós-voo.
3. **Pacote Controles, Pausa & Áudio**: menu de pausa real, Modos 1/2/3 + tamanho/deadzone dos joysticks, calibração/indicador de gamepad, mixer de volumes e sons de ESC/bateria/portal.
