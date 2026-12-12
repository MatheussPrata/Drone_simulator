import 'package:drone_simulator/simulation/quadrotor_physics_6dof.dart';

/// Identificadores dos exercícios do modo Treino Guiado.
enum TrainingExerciseId {
  stableHover,
  coordinatedTurn,
  gatePass,
  acroFlip,
  roofLanding,
}

/// Indicação visual da posição sugerida para os dois sticks durante um exercício.
class TrainingStickHint {
  final double leftX;
  final double leftY;
  final double rightX;
  final double rightY;
  final String caption;

  const TrainingStickHint({
    this.leftX = 0.0,
    this.leftY = 0.0,
    this.rightX = 0.0,
    this.rightY = 0.0,
    required this.caption,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrainingStickHint &&
          runtimeType == other.runtimeType &&
          leftX == other.leftX &&
          leftY == other.leftY &&
          rightX == other.rightX &&
          rightY == other.rightY &&
          caption == other.caption;

  @override
  int get hashCode => Object.hash(leftX, leftY, rightX, rightY, caption);
}

/// Definição de um exercício prático do modo Treino Guiado.
class TrainingExercise {
  final TrainingExerciseId id;
  final String title;
  final String instruction;
  final FlightControlMode recommendedFlightMode;
  final TrainingStickHint stickHint;
  final double targetX;
  final double targetY;
  final double targetZ;
  final bool requiresAcro;

  const TrainingExercise({
    required this.id,
    required this.title,
    required this.instruction,
    required this.recommendedFlightMode,
    required this.stickHint,
    required this.targetX,
    required this.targetY,
    required this.targetZ,
    this.requiresAcro = false,
  });

  /// Currículo padrão com os 5 exercícios em ordem progressiva.
  static const List<TrainingExercise> curriculum = [
    TrainingExercise(
      id: TrainingExerciseId.stableHover,
      title: 'Pairar Estável',
      instruction:
          'Decole e mantenha o drone estável próximo de 8 m de altitude por 3 segundos.',
      recommendedFlightMode: FlightControlMode.stabilized,
      stickHint: TrainingStickHint(
        leftY: 0.25,
        caption: 'Suba suavemente até 8 m e centralize os sticks',
      ),
      targetX: 0.0,
      targetY: 0.0,
      targetZ: 8.0,
      requiresAcro: false,
    ),
    TrainingExercise(
      id: TrainingExerciseId.coordinatedTurn,
      title: 'Curva Coordenada',
      instruction:
          'Avance em velocidade constante e combine Guinada + Rolagem para completar uma curva de 180°.',
      recommendedFlightMode: FlightControlMode.stabilized,
      stickHint: TrainingStickHint(
        leftX: 0.45,
        rightX: 0.45,
        rightY: 0.50,
        caption: 'Empurre Arfagem para frente e incline Guinada + Rolagem no mesmo lado',
      ),
      targetX: 20.0,
      targetY: 20.0,
      targetZ: 10.0,
      requiresAcro: false,
    ),
    TrainingExercise(
      id: TrainingExerciseId.gatePass,
      title: 'Passagem de Portal',
      instruction:
          'Alinhe o drone e atravesse o portal de treino no centro da abertura.',
      recommendedFlightMode: FlightControlMode.sport,
      stickHint: TrainingStickHint(
        rightY: 0.65,
        caption: 'Mantenha alinhamento central e atravesse o portal',
      ),
      targetX: 0.0,
      targetY: 35.0,
      targetZ: 10.0,
      requiresAcro: false,
    ),
    TrainingExercise(
      id: TrainingExerciseId.acroFlip,
      title: 'Giro 360° em Modo Acro',
      instruction:
          'Ative o modo Acro, ganhe altitude segura e execute um giro completo (360°) em Rolagem ou Arfagem.',
      recommendedFlightMode: FlightControlMode.acro,
      stickHint: TrainingStickHint(
        leftY: 0.60,
        rightX: 0.90,
        caption: 'Em Acro, dê impulso vertical e comande Roll/Pitch total',
      ),
      targetX: 0.0,
      targetY: 0.0,
      targetZ: 20.0,
      requiresAcro: true,
    ),
    TrainingExercise(
      id: TrainingExerciseId.roofLanding,
      title: 'Pouso em Telhado',
      instruction:
          'Aproxime-se de um telhado caminhável, reduza a velocidade e pouse suavemente sobre ele.',
      recommendedFlightMode: FlightControlMode.stabilized,
      stickHint: TrainingStickHint(
        leftY: -0.35,
        caption: 'Centralize sobre o telhado e desça suavemente até tocar',
      ),
      targetX: 25.0,
      targetY: 15.0,
      targetZ: 12.0,
      requiresAcro: false,
    ),
  ];
}
