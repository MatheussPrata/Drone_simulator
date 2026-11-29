import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/workshop.dart';
import 'package:drone_simulator/services/records_repository.dart';

/// Tela da Oficina de Drones: seleção, compra com moedas, inspeção e tuning.
class WorkshopScreen extends StatefulWidget {
  final RecordsRepository records;
  final DroneTuning initialTuning;
  final ValueChanged<DroneModel>? onModelSelected;
  final ValueChanged<DroneTuning>? onTuningChanged;

  const WorkshopScreen({
    super.key,
    required this.records,
    required this.initialTuning,
    this.onModelSelected,
    this.onTuningChanged,
  });

  @override
  State<WorkshopScreen> createState() => _WorkshopScreenState();
}

enum _InspectorTab { model, tuning }

class _WorkshopScreenState extends State<WorkshopScreen> {
  late DroneModel _focusedModel;
  late DroneTuning _tuning;
  _InspectorTab _activeTab = _InspectorTab.model;

  @override
  void initState() {
    super.initState();
    _focusedModel = widget.records.selectedDroneModel;
    _tuning = widget.initialTuning;
  }

  WorkshopState get _state => widget.records.workshopState;

  static Color _parseHex(String hex, {Color fallback = Colors.cyanAccent}) {
    final cleaned = hex.replaceFirst('#', '');
    if (cleaned.length != 6) return fallback;
    final parsed = int.tryParse('FF$cleaned', radix: 16);
    return parsed != null ? Color(parsed) : fallback;
  }

  static String _chassisLabel(DroneFrameType type) {
    return switch (type) {
      DroneFrameType.mini => '4 Motores · Compacto 249g',
      DroneFrameType.cinewhoop => '4 Motores · Dutos Protetores',
      DroneFrameType.cinema => '4 Motores · Gimbal Pro',
      DroneFrameType.racer => '4 Motores · X-Frame FPV',
      DroneFrameType.freestyle => '4 Motores · Bus Freestyle',
      DroneFrameType.longrange => '4 Motores · Braços 7" + GPS',
      DroneFrameType.hexacopter => '6 Motores · Hexacóptero',
      DroneFrameType.xclass => '4 Motores · X-Class Duplo',
    };
  }

  Future<void> _toggleUnlockMode() async {
    final prevSelected = _state.selectedDroneModelId;
    await widget.records.setAllDronesUnlocked(!_state.allDronesUnlocked);
    if (!mounted) return;
    setState(() {});
    final nowSelected = widget.records.selectedDroneModel;
    if (nowSelected.id != prevSelected) {
      widget.onModelSelected?.call(nowSelected);
    }
  }

  Future<void> _handlePrimaryAction() async {
    final model = _focusedModel;
    if (_state.selectedDroneModelId == model.id) return;

    if (_state.isUnlocked(model)) {
      final ok = await widget.records.selectDroneModel(model.id);
      if (!mounted || !ok) return;
      setState(() {});
      widget.onModelSelected?.call(model);
      return;
    }

    if (_state.canPurchase(model)) {
      final ok = await widget.records.purchaseDroneModel(model.id);
      if (!mounted || !ok) return;
      setState(() {});
      widget.onModelSelected?.call(model);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${model.name} comprado e equipado!'),
          backgroundColor: const Color(0xFF0E7C66),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _updateTuning(DroneTuning updated) {
    setState(() => _tuning = updated);
    widget.records.saveDroneTuning(updated);
    widget.onTuningChanged?.call(updated);
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    return Scaffold(
      backgroundColor: const Color(0xFF07111F),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF07111F), Color(0xFF0D1B2A), Color(0xFF091625)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(state),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 46,
                        child: _buildDroneList(state),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 54,
                        child: _buildInspectorPanel(state),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(WorkshopState state) {
    final isPreview = state.allDronesUnlocked;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.30),
        border: Border(
          bottom: BorderSide(color: Colors.white.withOpacity(0.08)),
        ),
      ),
      child: Row(
        children: [
          Material(
            color: Colors.white.withOpacity(0.08),
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => Navigator.of(context).maybePop(),
              child: const Padding(
                padding: EdgeInsets.all(6),
                child: Icon(
                  Icons.arrow_back_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'OFICINA DE DRONES',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            key: const Key('workshop_coins_badge'),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.amberAccent.withOpacity(0.14),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.amberAccent.withOpacity(0.45),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.monetization_on_rounded,
                  color: Colors.amberAccent,
                  size: 14,
                ),
                const SizedBox(width: 4),
                Text(
                  '${state.coins}',
                  style: const TextStyle(
                    color: Colors.amberAccent,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            key: const Key('workshop_unlock_mode_toggle'),
            borderRadius: BorderRadius.circular(20),
            onTap: _toggleUnlockMode,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: (isPreview ? Colors.cyanAccent : Colors.amberAccent)
                    .withOpacity(0.16),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: (isPreview ? Colors.cyanAccent : Colors.amberAccent)
                      .withOpacity(0.55),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isPreview
                        ? Icons.lock_open_rounded
                        : Icons.storefront_rounded,
                    color: isPreview ? Colors.cyanAccent : Colors.amberAccent,
                    size: 13,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    isPreview ? 'TODOS LIBERADOS' : 'MODO LOJA',
                    style: TextStyle(
                      color: isPreview ? Colors.cyanAccent : Colors.amberAccent,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDroneList(WorkshopState state) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: ListView.separated(
        padding: const EdgeInsets.all(6),
        itemCount: WorkshopCatalog.all.length,
        separatorBuilder: (_, __) => const SizedBox(height: 5),
        itemBuilder: (context, index) {
          final model = WorkshopCatalog.all[index];
          return _buildDroneCard(model, state);
        },
      ),
    );
  }

  Widget _buildDroneCard(DroneModel model, WorkshopState state) {
    final isFocused = _focusedModel.id == model.id;
    final isEquipped = state.selectedDroneModelId == model.id;
    final isOwned = state.isOwned(model.id);
    final ledColor = _parseHex(model.defaultLedHex);

    late final String statusLabel;
    late final Color statusColor;
    String? futurePriceHint;

    if (isEquipped) {
      statusLabel = 'EQUIPADO';
      statusColor = Colors.cyanAccent;
    } else if (model.priceCoins == 0 || model.unlockedByDefault) {
      statusLabel = 'GRÁTIS';
      statusColor = Colors.greenAccent;
    } else if (state.allDronesUnlocked) {
      statusLabel = 'LIBERADO';
      statusColor = Colors.tealAccent;
      futurePriceHint = '${model.priceCoins} 🪙';
    } else if (isOwned) {
      statusLabel = 'COMPRADO';
      statusColor = Colors.greenAccent;
    } else {
      statusLabel = '🔒 ${model.priceCoins} 🪙';
      statusColor = Colors.amberAccent;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('workshop_drone_card_${model.id}'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _focusedModel = model),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: isFocused
                ? ledColor.withOpacity(0.14)
                : Colors.white.withOpacity(0.035),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isFocused
                  ? ledColor.withOpacity(0.8)
                  : Colors.white.withOpacity(0.08),
              width: isFocused ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: ledColor.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: ledColor.withOpacity(0.65)),
                ),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CustomPaint(
                      painter: _DroneSilhouettePainter(
                        frameType: model.frameType,
                        ledColor: ledColor,
                        armColor: _parseHex(
                          model.defaultArmHex,
                          fallback: Colors.blueGrey,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      model.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${model.category} · ${model.profile.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.60),
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: statusColor.withOpacity(0.50),
                      ),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (futurePriceHint != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      futurePriceHint,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.48),
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInspectorPanel(WorkshopState state) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildInspectorTabs(),
          const SizedBox(height: 8),
          Expanded(
            child: _activeTab == _InspectorTab.model
                ? _buildModelTab(state)
                : _buildTuningTab(),
          ),
        ],
      ),
    );
  }

  Widget _buildInspectorTabs() {
    Widget buildTab({
      required Key key,
      required String label,
      required IconData icon,
      required bool active,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(vertical: 5),
            decoration: BoxDecoration(
              color: active
                  ? Colors.cyanAccent.withOpacity(0.18)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: active
                    ? Colors.cyanAccent.withOpacity(0.65)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 13,
                  color: active ? Colors.cyanAccent : Colors.white60,
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    color: active ? Colors.cyanAccent : Colors.white60,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.30),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        children: [
          buildTab(
            key: const Key('workshop_tab_model'),
            label: 'MODELO',
            icon: Icons.airplanemode_active_rounded,
            active: _activeTab == _InspectorTab.model,
            onTap: () => setState(() => _activeTab = _InspectorTab.model),
          ),
          const SizedBox(width: 4),
          buildTab(
            key: const Key('workshop_tab_tuning'),
            label: 'TUNING',
            icon: Icons.tune_rounded,
            active: _activeTab == _InspectorTab.tuning,
            onTap: () => setState(() => _activeTab = _InspectorTab.tuning),
          ),
        ],
      ),
    );
  }

  Widget _buildModelTab(WorkshopState state) {
    final model = _focusedModel;
    final ledColor = _parseHex(model.defaultLedHex);
    final armColor = _parseHex(model.defaultArmHex, fallback: Colors.blueGrey);
    final isEquipped = state.selectedDroneModelId == model.id;
    final isUnlocked = state.isUnlocked(model);
    final canBuy = state.canPurchase(model);

    final String statusExplain;
    if (model.priceCoins == 0 || model.unlockedByDefault) {
      statusExplain = 'Modelo inicial gratuito disponível para todos os pilotos.';
    } else if (state.allDronesUnlocked) {
      statusExplain =
          'Acesso livre (Preview) ativo · Preço no Modo Loja: ${model.priceCoins} 🪙';
    } else if (state.isOwned(model.id)) {
      statusExplain = 'Adquirido na Oficina · Pronto para equipar e voar.';
    } else {
      statusExplain =
          'Modo Loja ativo · Preço: ${model.priceCoins} 🪙 (Saldo: ${state.coins} 🪙)';
    }

    final String actionLabel;
    final Color actionBg;
    final Color actionFg;
    final VoidCallback? onAction;

    if (isEquipped) {
      actionLabel = 'EQUIPADO';
      actionBg = Colors.cyanAccent.withOpacity(0.22);
      actionFg = Colors.cyanAccent;
      onAction = null;
    } else if (isUnlocked) {
      actionLabel = 'EQUIPAR DRONE';
      actionBg = Colors.cyanAccent;
      actionFg = const Color(0xFF04131E);
      onAction = _handlePrimaryAction;
    } else if (canBuy) {
      actionLabel = 'COMPRAR · ${model.priceCoins} 🪙';
      actionBg = Colors.amberAccent;
      actionFg = const Color(0xFF1F1400);
      onAction = _handlePrimaryAction;
    } else {
      final missing = model.priceCoins - state.coins;
      actionLabel = 'FALTAM $missing 🪙';
      actionBg = Colors.white.withOpacity(0.10);
      actionFg = Colors.white54;
      onAction = null;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 66,
                      height: 66,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          colors: [
                            ledColor.withOpacity(0.26),
                            Colors.black.withOpacity(0.40),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: ledColor.withOpacity(0.55),
                        ),
                      ),
                      child: CustomPaint(
                        painter: _DroneSilhouettePainter(
                          frameType: model.frameType,
                          ledColor: ledColor,
                          armColor: armColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  model.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: ledColor.withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  model.category,
                                  style: TextStyle(
                                    color: ledColor,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _chassisLabel(model.frameType),
                            style: TextStyle(
                              color: Colors.cyanAccent.withOpacity(0.88),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            model.description,
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.72),
                              fontSize: 10.5,
                              height: 1.25,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _buildStatBar('Velocidade', model.speedRating, Colors.cyanAccent),
                const SizedBox(height: 5),
                _buildStatBar('Agilidade', model.agilityRating, Colors.purpleAccent),
                const SizedBox(height: 5),
                _buildStatBar('Bateria', model.batteryRating, Colors.greenAccent),
                const SizedBox(height: 5),
                _buildStatBar('Estabilidade', model.stabilityRating, Colors.amberAccent),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.28),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.08),
                    ),
                  ),
                  child: Text(
                    statusExplain,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.75),
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 36,
          child: ElevatedButton(
            key: const Key('workshop_action_button'),
            onPressed: onAction,
            style: ElevatedButton.styleFrom(
              backgroundColor: actionBg,
              disabledBackgroundColor: actionBg,
              foregroundColor: actionFg,
              disabledForegroundColor: actionFg,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
                side: BorderSide(
                  color: isEquipped
                      ? Colors.cyanAccent.withOpacity(0.6)
                      : Colors.transparent,
                ),
              ),
            ),
            child: Text(
              actionLabel,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatBar(String label, double value, Color color) {
    final clamped = value.clamp(0.0, 1.0);
    return Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(
            label,
            style: TextStyle(
              color: Colors.white.withOpacity(0.75),
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: clamped,
              minHeight: 6,
              backgroundColor: Colors.white.withOpacity(0.10),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 28,
          child: Text(
            '${(clamped * 100).round()}',
            textAlign: TextAlign.right,
            style: TextStyle(
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTuningTab() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'COR DOS LEDS & RASTROS',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                  minimumSize: const Size(0, 22),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => _updateTuning(const DroneTuning()),
                child: const Text(
                  'Padrão',
                  style: TextStyle(color: Colors.cyanAccent, fontSize: 10),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final hex in DroneTuning.ledPalette)
                _buildColorSwatch(
                  hex: hex,
                  selected: _tuning.ledColorHex == hex,
                  onTap: () => _updateTuning(_tuning.copyWith(ledColorHex: hex)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'COR DOS BRAÇOS',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final hex in DroneTuning.armPalette)
                _buildColorSwatch(
                  hex: hex,
                  selected: _tuning.armColorHex == hex,
                  onTap: () => _updateTuning(_tuning.copyWith(armColorHex: hex)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          _buildTuningSlider(
            label: 'FOV 3D',
            valueText: '${_tuning.cameraFovDeg.round()}°',
            value: _tuning.cameraFovDeg,
            min: 55.0,
            max: 105.0,
            divisions: 50,
            onChanged: (v) => _updateTuning(_tuning.copyWith(cameraFovDeg: v)),
          ),
          _buildTuningSlider(
            label: 'Peso',
            valueText: '${(_tuning.weightMultiplier * 100).round()}%',
            value: _tuning.weightMultiplier,
            min: 0.80,
            max: 1.30,
            divisions: 25,
            onChanged: (v) =>
                _updateTuning(_tuning.copyWith(weightMultiplier: v)),
          ),
          _buildTuningSlider(
            label: 'Bateria',
            valueText: '${(_tuning.batteryCapacityMultiplier * 100).round()}%',
            value: _tuning.batteryCapacityMultiplier,
            min: 0.75,
            max: 1.50,
            divisions: 30,
            onChanged: (v) =>
                _updateTuning(_tuning.copyWith(batteryCapacityMultiplier: v)),
          ),
        ],
      ),
    );
  }

  Widget _buildColorSwatch({
    required String hex,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final color = _parseHex(hex);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? Colors.white : Colors.white24,
            width: selected ? 2.4 : 1.0,
          ),
          boxShadow: selected
              ? [BoxShadow(color: color.withOpacity(0.7), blurRadius: 8)]
              : null,
        ),
      ),
    );
  }

  Widget _buildTuningSlider({
    required String label,
    required String valueText,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Text(
              valueText,
              style: const TextStyle(
                color: Colors.cyanAccent,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
            activeTrackColor: Colors.cyanAccent,
            inactiveTrackColor: Colors.white12,
            thumbColor: Colors.cyanAccent,
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

/// Desenha uma silhueta vetorial superior distinta para cada chassi de drone.
class _DroneSilhouettePainter extends CustomPainter {
  final DroneFrameType frameType;
  final Color ledColor;
  final Color armColor;

  const _DroneSilhouettePainter({
    required this.frameType,
    required this.ledColor,
    required this.armColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) * 0.42;

    final armPaint = Paint()
      ..color = armColor.computeLuminance() < 0.15
          ? const Color(0xFF7D8B99)
          : armColor
      ..strokeWidth = frameType == DroneFrameType.mini ? 2.0 : 2.8
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final bodyPaint = Paint()
      ..color = const Color(0xFF2B3440)
      ..style = PaintingStyle.fill;

    final ledPaint = Paint()
      ..color = ledColor
      ..style = PaintingStyle.fill;

    final propPaint = Paint()
      ..color = ledColor.withOpacity(0.45)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    final List<Offset> motors;
    if (frameType == DroneFrameType.hexacopter) {
      motors = List.generate(6, (i) {
        final angle = (i * math.pi / 3) + math.pi / 6;
        return Offset(
          center.dx + math.cos(angle) * radius * 0.96,
          center.dy + math.sin(angle) * radius * 0.96,
        );
      });
    } else {
      final scale = switch (frameType) {
        DroneFrameType.mini => 0.78,
        DroneFrameType.longrange => 1.0,
        DroneFrameType.xclass => 1.02,
        _ => 0.88,
      };
      final dx = radius * scale * 0.78;
      final dy = radius * scale * 0.72;
      motors = [
        Offset(center.dx - dx, center.dy - dy),
        Offset(center.dx + dx, center.dy - dy),
        Offset(center.dx - dx, center.dy + dy),
        Offset(center.dx + dx, center.dy + dy),
      ];
    }

    for (final m in motors) {
      if (frameType == DroneFrameType.xclass) {
        final dir = m - center;
        final len = dir.distance == 0 ? 1.0 : dir.distance;
        final perp = Offset(-dir.dy / len, dir.dx / len) * 2.0;
        canvas.drawLine(center + perp, m + perp, armPaint);
        canvas.drawLine(center - perp, m - perp, armPaint);
      } else {
        canvas.drawLine(center, m, armPaint);
      }
    }

    // Corpo central
    if (frameType == DroneFrameType.hexacopter) {
      canvas.drawCircle(center, radius * 0.34, bodyPaint);
      canvas.drawCircle(center, radius * 0.16, ledPaint);
    } else {
      final bodyW = frameType == DroneFrameType.cinema ? radius * 0.50 : radius * 0.34;
      final bodyH = frameType == DroneFrameType.freestyle ? radius * 0.76 : radius * 0.56;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: center, width: bodyW, height: bodyH),
          const Radius.circular(3),
        ),
        bodyPaint,
      );
      canvas.drawRect(
        Rect.fromCenter(
          center: center,
          width: bodyW * 0.35,
          height: bodyH * 0.65,
        ),
        ledPaint,
      );
    }

    // Motores, hélices e dutos
    final propR = switch (frameType) {
      DroneFrameType.mini => radius * 0.22,
      DroneFrameType.cinewhoop => radius * 0.28,
      DroneFrameType.longrange => radius * 0.34,
      DroneFrameType.xclass => radius * 0.35,
      DroneFrameType.hexacopter => radius * 0.24,
      _ => radius * 0.26,
    };
    for (final m in motors) {
      if (frameType == DroneFrameType.cinewhoop) {
        canvas.drawCircle(
          m,
          propR,
          Paint()
            ..color = ledColor.withOpacity(0.75)
            ..strokeWidth = 2.0
            ..style = PaintingStyle.stroke,
        );
      } else {
        canvas.drawCircle(m, propR, propPaint);
      }
      canvas.drawCircle(m, 2.2, ledPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _DroneSilhouettePainter oldDelegate) {
    return oldDelegate.frameType != frameType ||
        oldDelegate.ledColor != ledColor ||
        oldDelegate.armColor != armColor;
  }
}
