import 'dart:math';

/// Tipos de obstáculos sólidos compartilhados entre a física (Dart) e a
/// renderização 3D (Three.js).
///
/// A mesma lista gerada por [WorldGenerator] alimenta colisão, cena 3D e
/// minimapa, garantindo que o drone nunca atravesse algo que está visível.
enum ObstacleType {
  building,
  tree,
  tower,
  rock,
  dam,
  pillar,
  hangar,
  container,
  crane,
  ship,
  lighthouse,
  bridgeDeck,
}

/// Zona de água (lago, rio, represa ou costa) compartilhada entre física e 3D.
class WaterZone {
  final String id;
  final double x;
  final double y;
  final double width;
  final double depth;
  final double radius;
  final double surfaceZ;

  const WaterZone({
    required this.id,
    required this.x,
    required this.y,
    this.width = 0.0,
    this.depth = 0.0,
    this.radius = 0.0,
    this.surfaceZ = 0.09,
  });

  bool get isCircular => radius > 0.0;

  bool containsPoint(double px, double py) {
    if (isCircular) {
      final dx = px - x;
      final dy = py - y;
      return (dx * dx + dy * dy) <= (radius * radius);
    }
    return (px - x).abs() <= width / 2.0 && (py - y).abs() <= depth / 2.0;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'x': double.parse(x.toStringAsFixed(2)),
        'y': double.parse(y.toStringAsFixed(2)),
        'width': double.parse(width.toStringAsFixed(2)),
        'depth': double.parse(depth.toStringAsFixed(2)),
        'radius': double.parse(radius.toStringAsFixed(2)),
        'surfaceZ': double.parse(surfaceZ.toStringAsFixed(2)),
        'level': double.parse(surfaceZ.toStringAsFixed(2)),
      };
}

/// Obstáculo sólido posicionado em metros relativos ao Home (0,0).
///
/// [x] cresce a leste e [y] cresce ao norte (mesma convenção do
/// `SimulatorController`). Obstáculos cilíndricos (árvores, torres, rochas)
/// usam [radius]; os demais usam [width] x [depth] (AABB alinhada aos eixos).
class WorldObstacle {
  final String id;
  final ObstacleType type;

  /// Centro do obstáculo em metros a leste do Home.
  final double x;

  /// Centro do obstáculo em metros ao norte do Home.
  final double y;

  /// Extensão em X (metros) para obstáculos em caixa.
  final double width;

  /// Extensão em Y (metros) para obstáculos em caixa.
  final double depth;

  /// Altura/ topo do obstáculo em metros (relativo ao solo).
  final double height;

  /// Base do obstáculo em metros (relativo ao solo). Acima de zero permite
  /// que o drone passe livremente por baixo (pontes, pórticos e passarelas).
  final double baseHeight;

  /// Raio de colisão para obstáculos cilíndricos. Zero = caixa.
  final double radius;

  /// Indica se o obstáculo é apenas um colisor complementar de uma peça já
  /// desenhada pela malha principal (ex.: lança do guindaste, superestrutura
  /// do navio e paredões do cânion). Quando verdadeiro, o renderer 3D não
  /// cria geometria duplicada, mas a física continua colidindo normalmente.
  final bool collisionOnly;

  /// Indica se o obstáculo possui movimento de patrulha/tráfego.
  final bool isMoving;

  /// Amplitude do deslocamento senoidal em X (metros).
  final double patrolAmpX;

  /// Amplitude do deslocamento cossenoidal em Y (metros).
  final double patrolAmpY;

  /// Velocidade angular do ciclo de patrulha (rad/s).
  final double patrolSpeed;

  /// Fase inicial do ciclo de patrulha (rad).
  final double patrolPhase;

  const WorldObstacle({
    required this.id,
    required this.type,
    required this.x,
    required this.y,
    this.width = 0.0,
    this.depth = 0.0,
    required this.height,
    this.baseHeight = 0.0,
    this.radius = 0.0,
    this.collisionOnly = false,
    this.isMoving = false,
    this.patrolAmpX = 0.0,
    this.patrolAmpY = 0.0,
    this.patrolSpeed = 1.0,
    this.patrolPhase = 0.0,
  });

  /// Retorna o obstáculo na posição interpolada no instante [timeSec].
  WorldObstacle atTime(double timeSec) {
    if (!isMoving && patrolAmpX == 0.0 && patrolAmpY == 0.0) {
      return this;
    }
    final nx = x + sin(timeSec * patrolSpeed + patrolPhase) * patrolAmpX;
    final ny = y + cos(timeSec * patrolSpeed + patrolPhase) * patrolAmpY;
    return WorldObstacle(
      id: id,
      type: type,
      x: nx,
      y: ny,
      width: width,
      depth: depth,
      height: height,
      baseHeight: baseHeight,
      radius: radius,
      collisionOnly: collisionOnly,
      isMoving: isMoving,
      patrolAmpX: patrolAmpX,
      patrolAmpY: patrolAmpY,
      patrolSpeed: patrolSpeed,
      patrolPhase: patrolPhase,
    );
  }

  bool get isCylindrical => radius > 0.0;

  /// Topo do obstáculo (usado para pouso em telhado).
  double get top => height;

  bool get isWalkableRoof =>
      type == ObstacleType.building ||
      type == ObstacleType.hangar ||
      type == ObstacleType.dam ||
      type == ObstacleType.container ||
      type == ObstacleType.ship ||
      type == ObstacleType.bridgeDeck;

  /// Verifica se o ponto ([px], [py]) colide com o obstáculo considerando o
  /// raio do drone em [droneRadius].
  ///
  /// [z] é a altitude do centro do drone. Quando informada, obstáculos com
  /// [baseHeight] maior que zero deixam o drone passar livremente por baixo
  /// (ex.: pontes e pórticos) e também não colidem quando o drone está acima
  /// do topo (pouso no convés/telhado).
  bool collidesAt(double px, double py, double droneRadius, [double z = 0.0]) {
    if (!_overlapsFootprint(px, py, droneRadius)) return false;
    if (baseHeight > 0.0 && z < baseHeight - droneRadius) return false;
    if (z >= height) return false;
    return true;
  }

  bool _overlapsFootprint(double px, double py, double droneRadius) {
    if (isCylindrical) {
      final dx = px - x;
      final dy = py - y;
      return sqrt(dx * dx + dy * dy) < (radius + droneRadius);
    }
    return (px - x).abs() < (width / 2 + droneRadius) &&
        (py - y).abs() < (depth / 2 + droneRadius);
  }

  /// Verifica se o ponto está sobre a projeção horizontal do obstáculo,
  /// sem margem (usado para pouso em telhado).
  bool coversPoint(double px, double py) {
    if (isCylindrical) {
      final dx = px - x;
      final dy = py - y;
      return sqrt(dx * dx + dy * dy) <= radius;
    }
    return (px - x).abs() <= width / 2 && (py - y).abs() <= depth / 2;
  }

  /// Empurra o ponto para fora do obstáculo, retornando a nova posição e a
  /// normal de impacto (usada para zerar a componente normal da velocidade).
  ///
  /// Quando [z] está na faixa inferior de um obstáculo suspenso
  /// ([baseHeight] > 0), a resolução é vertical para baixo, mantendo o drone
  /// abaixo do convés/pórtico. Caso contrário a resolução é horizontal.
  ({
    double x,
    double y,
    double normalX,
    double normalY,
    double z,
    bool pushedDown,
  }) resolve(
    double px,
    double py,
    double droneRadius, [
    double z = 0.0,
  ]) {
    // Colisão com a face inferior de um obstáculo suspenso: empurra para baixo.
    if (baseHeight > 0.0 &&
        _overlapsFootprint(px, py, droneRadius) &&
        z >= baseHeight - droneRadius &&
        z < baseHeight) {
      return (
        x: px,
        y: py,
        normalX: 0.0,
        normalY: 0.0,
        z: baseHeight - droneRadius,
        pushedDown: true,
      );
    }

    if (isCylindrical) {
      final dx = px - x;
      final dy = py - y;
      final dist = sqrt(dx * dx + dy * dy);
      if (dist <= 0.0001) {
        return (
          x: px,
          y: py + radius + droneRadius,
          normalX: 0.0,
          normalY: 1.0,
          z: z,
          pushedDown: false,
        );
      }
      final nx = dx / dist;
      final ny = dy / dist;
      final targetDist = radius + droneRadius;
      return (
        x: x + nx * targetDist,
        y: y + ny * targetDist,
        normalX: nx,
        normalY: ny,
        z: z,
        pushedDown: false,
      );
    }

    // Caixa: resolve pelo eixo de menor penetração.
    final halfW = width / 2 + droneRadius;
    final halfD = depth / 2 + droneRadius;
    final penetrationX = halfW - (px - x).abs();
    final penetrationY = halfD - (py - y).abs();

    if (penetrationX < penetrationY) {
      final nx = (px - x) >= 0 ? 1.0 : -1.0;
      return (
        x: x + nx * halfW,
        y: py,
        normalX: nx,
        normalY: 0.0,
        z: z,
        pushedDown: false,
      );
    }
    final ny = (py - y) >= 0 ? 1.0 : -1.0;
    return (
      x: px,
      y: y + ny * halfD,
      normalX: 0.0,
      normalY: ny,
      z: z,
      pushedDown: false,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'x': double.parse(x.toStringAsFixed(2)),
        'y': double.parse(y.toStringAsFixed(2)),
        'width': double.parse(width.toStringAsFixed(2)),
        'depth': double.parse(depth.toStringAsFixed(2)),
        'height': double.parse(height.toStringAsFixed(2)),
        'baseHeight': double.parse(baseHeight.toStringAsFixed(2)),
        'radius': double.parse(radius.toStringAsFixed(2)),
        'collisionOnly': collisionOnly,
        'isMoving': isMoving,
        'patrolAmpX': double.parse(patrolAmpX.toStringAsFixed(2)),
        'patrolAmpY': double.parse(patrolAmpY.toStringAsFixed(2)),
        'patrolSpeed': double.parse(patrolSpeed.toStringAsFixed(3)),
        'patrolPhase': double.parse(patrolPhase.toStringAsFixed(3)),
      };
}
