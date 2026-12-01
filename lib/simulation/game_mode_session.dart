/// Modo de jogo do simulador.
enum SimulatorMode {
  freeFlight,
  gateRace,
  timeAttack,
  freestyle,
  missions,
  training,
}

/// Ciclo de vida comum a todos os modos de jogo do simulador.
///
/// Cada modo expõe [start], [update], [restart], [abort] e [dispose] para que o
/// [SimulatorController] não precise repetir o mesmo `switch` em vários pontos
/// (troca de modo, reinício de sessão, respawn etc.).
abstract class GameModeSession {
  /// Modo representado por esta sessão.
  SimulatorMode get mode;

  /// Indica se a sessão está em execução.
  bool get isRunning;

  /// Tempo acumulado desde o último [start]/[restart].
  double get elapsedSeconds;

  /// Inicializa os recursos do modo.
  void start();

  /// Avança o relógio do modo e dispara o hook de atualização, se houver.
  void update(double dt);

  /// Reinicia a sessão no mesmo cenário.
  void restart();

  /// Encerra a sessão sem descartar a instância.
  void abort();

  /// Libera a sessão; chamadas posteriores são ignoradas.
  void dispose();
}

/// Adaptador leve que liga o ciclo de vida a callbacks injetados.
///
/// O controlador usa os callbacks para criar/reiniciar os managers de corrida,
/// freestyle e missões, mantendo a lógica de domínio fora da abstração.
class GameModeSessionAdapter implements GameModeSession {
  @override
  final SimulatorMode mode;

  final void Function()? onStart;
  final void Function(double dt)? onUpdate;
  final void Function()? onRestart;
  final void Function()? onAbort;
  final void Function()? onDispose;

  bool _running = false;
  bool _disposed = false;
  double _elapsedSeconds = 0.0;

  GameModeSessionAdapter({
    required this.mode,
    this.onStart,
    this.onUpdate,
    this.onRestart,
    this.onAbort,
    this.onDispose,
  });

  @override
  bool get isRunning => _running;

  @override
  double get elapsedSeconds => _elapsedSeconds;

  @override
  void start() {
    if (_disposed) return;
    _running = true;
    _elapsedSeconds = 0.0;
    onStart?.call();
  }

  @override
  void update(double dt) {
    if (_disposed || !_running || dt <= 0.0) return;
    _elapsedSeconds += dt;
    onUpdate?.call(dt);
  }

  @override
  void restart() {
    if (_disposed) return;
    _running = true;
    _elapsedSeconds = 0.0;
    onRestart?.call();
  }

  @override
  void abort() {
    if (_disposed) return;
    _running = false;
    _elapsedSeconds = 0.0;
    onAbort?.call();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _running = false;
    _elapsedSeconds = 0.0;
    onDispose?.call();
    _disposed = true;
  }
}

/// Sessão de Voo Livre (sem manager de competição).
class FreeFlightSession extends GameModeSessionAdapter {
  FreeFlightSession({
    super.onStart,
    super.onUpdate,
    super.onRestart,
    super.onAbort,
    super.onDispose,
  }) : super(mode: SimulatorMode.freeFlight);
}

/// Sessão de corrida por portais (circuito cronometrado).
class GateRaceSession extends GameModeSessionAdapter {
  GateRaceSession({
    super.onStart,
    super.onUpdate,
    super.onRestart,
    super.onAbort,
    super.onDispose,
  }) : super(mode: SimulatorMode.gateRace);
}

/// Sessão de Ataque ao Tempo (variação da corrida por portais).
class TimeAttackSession extends GameModeSessionAdapter {
  TimeAttackSession({
    super.onStart,
    super.onUpdate,
    super.onRestart,
    super.onAbort,
    super.onDispose,
  }) : super(mode: SimulatorMode.timeAttack);
}

/// Sessão de Freestyle (manobras e combos).
class FreestyleSession extends GameModeSessionAdapter {
  FreestyleSession({
    super.onStart,
    super.onUpdate,
    super.onRestart,
    super.onAbort,
    super.onDispose,
  }) : super(mode: SimulatorMode.freestyle);
}

/// Sessão de Missões aéreas.
class MissionSession extends GameModeSessionAdapter {
  MissionSession({
    super.onStart,
    super.onUpdate,
    super.onRestart,
    super.onAbort,
    super.onDispose,
  }) : super(mode: SimulatorMode.missions);
}

/// Sessão da Escola de Voo (exercícios de treinamento).
class TrainingSession extends GameModeSessionAdapter {
  TrainingSession({
    super.onStart,
    super.onUpdate,
    super.onRestart,
    super.onAbort,
    super.onDispose,
  }) : super(mode: SimulatorMode.training);
}

/// Fábrica que instancia o adaptador correto para cada [SimulatorMode].
class GameModeSessionFactory {
  const GameModeSessionFactory._();

  static GameModeSession create(
    SimulatorMode mode, {
    void Function()? onStart,
    void Function(double dt)? onUpdate,
    void Function()? onRestart,
    void Function()? onAbort,
    void Function()? onDispose,
  }) {
    return switch (mode) {
      SimulatorMode.freeFlight => FreeFlightSession(
          onStart: onStart,
          onUpdate: onUpdate,
          onRestart: onRestart,
          onAbort: onAbort,
          onDispose: onDispose,
        ),
      SimulatorMode.gateRace => GateRaceSession(
          onStart: onStart,
          onUpdate: onUpdate,
          onRestart: onRestart,
          onAbort: onAbort,
          onDispose: onDispose,
        ),
      SimulatorMode.timeAttack => TimeAttackSession(
          onStart: onStart,
          onUpdate: onUpdate,
          onRestart: onRestart,
          onAbort: onAbort,
          onDispose: onDispose,
        ),
      SimulatorMode.freestyle => FreestyleSession(
          onStart: onStart,
          onUpdate: onUpdate,
          onRestart: onRestart,
          onAbort: onAbort,
          onDispose: onDispose,
        ),
      SimulatorMode.missions => MissionSession(
          onStart: onStart,
          onUpdate: onUpdate,
          onRestart: onRestart,
          onAbort: onAbort,
          onDispose: onDispose,
        ),
      SimulatorMode.training => TrainingSession(
          onStart: onStart,
          onUpdate: onUpdate,
          onRestart: onRestart,
          onAbort: onAbort,
          onDispose: onDispose,
        ),
    };
  }
}
