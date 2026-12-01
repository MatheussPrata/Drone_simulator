import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:drone_simulator/models/campaign_progression.dart';
import 'package:drone_simulator/models/drone_profile.dart';
import 'package:drone_simulator/models/radio.dart';
import 'package:drone_simulator/models/workshop.dart';
import 'package:drone_simulator/models/workshop_parts.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/services/remote_catalog_service.dart';
import 'package:drone_simulator/widgets/workshop_3d_preview.dart';

/// Oficina & Garagem 3D: drones, visual, peças, rádios e tuning por drone.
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

enum _WorkshopTab { model, visual, parts, radio, tuning }

class _WorkshopScreenState extends State<WorkshopScreen> {
  late DroneModel _focusedModel;
  late DroneTuning _tuning;
  late String _focusedRadioId;
  late DroneStats _equippedBaselineStats;
  _WorkshopTab _activeTab = _WorkshopTab.model;
  bool _syncingCatalog = false;

  @override
  void initState() {
    super.initState();
    _focusedModel = widget.records.selectedDroneModel;
    _tuning = widget.initialTuning;
    _focusedRadioId = widget.records.workshopState.radioState.selectedRadioId;
    _refreshEquippedBaselineStats();
  }

  void _refreshEquippedBaselineStats() {
    final equipped = widget.records.selectedDroneModel;
    _equippedBaselineStats = DroneStatsCalculator.forModel(
      equipped,
      tuning: widget.records.tuningForModel(equipped.id),
    );
  }

  WorkshopState get _state => widget.records.workshopState;
  RadioState get _radioState => _state.radioState;
  RadioModel get _focusedRadio =>
      RadioCatalog.byId(_focusedRadioId) ??
      RadioCatalog.byId(_radioState.selectedRadioId) ??
      RadioCatalog.defaultRadios.first;

  static Color _parseHex(String hex, {Color fallback = Colors.cyanAccent}) {
    final cleaned = hex.replaceFirst('#', '');
    if (cleaned.length != 6) return fallback;
    final parsed = int.tryParse('FF$cleaned', radix: 16);
    return parsed != null ? Color(parsed) : fallback;
  }

  static Color _colorFromInt(int value) =>
      Color(0xFF000000 | (value & 0xFFFFFF));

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

  void _showSnack(String message, {Color? backgroundColor}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: IgnorePointer(child: Text(message)),
        hitTestBehavior: HitTestBehavior.translucent,
        backgroundColor: backgroundColor,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _focusModel(DroneModel model) {
    final saved = widget.records.tuningForModel(model.id);
    setState(() {
      _focusedModel = model;
      _tuning = saved;
    });
  }

  /// Confirmação obrigatória para qualquer compra paga (priceCoins > 0).
  Future<bool> _confirmPaidPurchase({
    required String itemName,
    required int price,
  }) async {
    if (price <= 0) return true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('workshop_purchase_confirm_dialog'),
        backgroundColor: const Color(0xFF0D1B2A),
        title: const Text(
          'Confirmar compra',
          style: TextStyle(color: Colors.white, fontSize: 15),
        ),
        content: Text(
          'Deseja comprar "$itemName" por $price 🪙?',
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
        actions: [
          TextButton(
            key: const Key('workshop_purchase_cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            key: const Key('workshop_purchase_confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  String _partDisplayName(String partId) {
    return WorkshopPartsCatalog.motorById(partId)?.name ??
        WorkshopPartsCatalog.propellerById(partId)?.name ??
        WorkshopPartsCatalog.cameraById(partId)?.name ??
        WorkshopPartsCatalog.batteryById(partId)?.name ??
        WorkshopPartsCatalog.gpsModuleById(partId)?.name ??
        WorkshopPartsCatalog.decalById(partId)?.name ??
        partId;
  }

  Future<void> _toggleUnlockMode() async {
    final prevSelected = _state.selectedDroneModelId;
    await widget.records.setAllDronesUnlocked(!_state.allDronesUnlocked);
    if (!mounted) return;
    final focused = WorkshopCatalog.byId(_focusedModel.id) ?? _focusedModel;
    setState(() {
      _focusedModel = focused;
      _tuning = widget.records.tuningForModel(focused.id);
    });
    final nowSelected = widget.records.selectedDroneModel;
    if (nowSelected.id != prevSelected) {
      _refreshEquippedBaselineStats();
      widget.onModelSelected?.call(nowSelected);
      widget.onTuningChanged?.call(
        widget.records.tuningForModel(nowSelected.id),
      );
    }
  }

  Future<void> _handlePrimaryAction() async {
    final model = _focusedModel;
    if (_state.selectedDroneModelId == model.id) return;

    if (_state.isUnlocked(model)) {
      final ok = await widget.records.selectDroneModel(model.id);
      if (!mounted || !ok) return;
      final saved = widget.records.tuningForModel(model.id);
      setState(() {
        _focusedModel = model;
        _tuning = saved;
        _refreshEquippedBaselineStats();
      });
      widget.onModelSelected?.call(model);
      widget.onTuningChanged?.call(saved);
      return;
    }

    if (_state.canPurchase(model)) {
      if (!widget.records.isDroneUnlockedInCampaign(model.id) &&
          !_state.allDronesUnlocked) {
        _showSnack(
          CampaignCatalog.requirementFor(model.id).describeRequirement(),
          backgroundColor: Colors.amber.shade800,
        );
        return;
      }
      final confirmed = await _confirmPaidPurchase(
        itemName: model.name,
        price: model.priceCoins,
      );
      if (!mounted || !confirmed) return;
      final ok = await widget.records.purchaseDroneModel(model.id);
      if (!mounted || !ok) return;
      final saved = widget.records.tuningForModel(model.id);
      setState(() {
        _focusedModel = model;
        _tuning = saved;
        _refreshEquippedBaselineStats();
      });
      widget.onModelSelected?.call(model);
      widget.onTuningChanged?.call(saved);
      _showSnack(
        '${model.name} comprado e equipado!',
        backgroundColor: const Color(0xFF0E7C66),
      );
    }
  }

  void _updateTuning(DroneTuning updated) {
    setState(() => _tuning = updated);
    unawaited(widget.records.saveTuningForModel(_focusedModel.id, updated));
    if (_focusedModel.id == _state.selectedDroneModelId) {
      widget.onTuningChanged?.call(updated);
    }
  }

  /// Restaura apenas cores e adesivo, preservando peças e tuning funcional.
  void _restoreVisualOnly() {
    final motor = WorkshopPartsCatalog.motorById(_tuning.motorPartId) ??
        WorkshopPartsCatalog.defaultMotors.first;
    final propeller =
        WorkshopPartsCatalog.propellerById(_tuning.propellerPartId) ??
            WorkshopPartsCatalog.defaultPropellers.first;
    _updateTuning(
      _tuning.copyWith(
        ledColorHex: _focusedModel.defaultLedHex,
        armColorHex: _focusedModel.defaultArmHex,
        motorColorHex: motor.defaultColorHex,
        propellerColorHex: propeller.defaultColorHex,
        decalId: 'none',
        decalAccentHex: 0xFF00E5FF,
      ),
    );
    _showSnack(
      'Visual restaurado — peças equipadas mantidas.',
      backgroundColor: const Color(0xFF0E7C66),
    );
  }

  Future<void> _syncCatalog() async {
    if (_syncingCatalog) return;
    setState(() => _syncingCatalog = true);
    RemoteCatalogPayload? payload;
    try {
      final service = RemoteCatalogService();
      payload = await service.fetchAndApply();
      if (payload != null) {
        await widget.records.cacheRemoteCatalogJson(
          jsonEncode(payload.toJson()),
        );
      }
    } catch (_) {
      payload = null;
    }
    if (!mounted) return;
    setState(() {
      _syncingCatalog = false;
      _focusedModel = WorkshopCatalog.byId(_focusedModel.id) ?? _focusedModel;
      _tuning = widget.records.tuningForModel(_focusedModel.id);
      _focusedRadioId =
          RadioCatalog.byId(_focusedRadioId)?.id ?? _radioState.selectedRadioId;
      _refreshEquippedBaselineStats();
    });
    _showSnack(
      payload == null
          ? 'Catálogo online indisponível agora.'
          : 'Catálogo online atualizado (${payload.catalogVersion}).',
      backgroundColor: payload == null ? Colors.orange.shade800 : null,
    );
  }

  Future<void> _usePart({
    required String partId,
    required int price,
    required DroneTuning Function() apply,
  }) async {
    final owned = _state.isPartOwned(partId) || _state.allDronesUnlocked;
    if (!owned) {
      if (!widget.records.isPartUnlockedInCampaign(partId)) {
        _showSnack(
          CampaignCatalog.requirementFor(partId).describeRequirement(),
          backgroundColor: Colors.amber.shade800,
        );
        return;
      }
      if (!_state.canAfford(price)) {
        _showSnack(
          'Moedas insuficientes para esta peça.',
          backgroundColor: Colors.redAccent,
        );
        return;
      }
      final confirmed = await _confirmPaidPurchase(
        itemName: _partDisplayName(partId),
        price: price,
      );
      if (!mounted || !confirmed) return;
      final ok = await widget.records.purchasePart(partId);
      if (!mounted || !ok) return;
      setState(() {});
      _showSnack('Peça comprada e instalada!');
    }
    _updateTuning(apply());
  }

  Future<void> _equipDecal(DecalStyle decal) async {
    await _usePart(
      partId: decal.id,
      price: decal.priceCoins,
      apply: () => _tuning.copyWith(
        decalId: decal.id,
        decalAccentHex: decal.defaultAccentHex,
      ),
    );
  }

  Future<void> _handleRadioAction() async {
    final radio = _focusedRadio;
    if (_radioState.selectedRadioId == radio.id) return;
    final bool ok;
    if (_radioState.isOwned(radio.id)) {
      ok = await widget.records.selectRadio(radio.id);
    } else {
      if (!widget.records.isRadioUnlockedInCampaign(radio.id) &&
          !_state.allDronesUnlocked) {
        _showSnack(
          CampaignCatalog.requirementFor(radio.id).describeRequirement(),
          backgroundColor: Colors.amber.shade800,
        );
        return;
      }
      final confirmed = await _confirmPaidPurchase(
        itemName: radio.name,
        price: radio.priceCoins,
      );
      if (!mounted || !confirmed) return;
      ok = await widget.records.purchaseRadio(radio.id);
    }
    if (!mounted) return;
    setState(() {
      _focusedRadioId = radio.id;
    });
    if (!ok) {
      _showSnack(
        'Moedas insuficientes para comprar este rádio.',
        backgroundColor: Colors.redAccent,
      );
    }
  }

  Future<void> _upgradeFocusedRadio() async {
    final radio = _focusedRadio;
    final ok = await widget.records.upgradeRadio(radio.id);
    if (!mounted) return;
    setState(() {});
    if (!ok) {
      _showSnack(
        'Não foi possível melhorar a antena agora.',
        backgroundColor: Colors.redAccent,
      );
    }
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
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 44,
                        child: _buildPreviewColumn(),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 56,
                        child: _buildInspectorColumn(state),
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
            borderRadius: BorderRadius.circular(7),
            child: InkWell(
              borderRadius: BorderRadius.circular(7),
              onTap: () => Navigator.of(context).maybePop(),
              child: const Padding(
                padding: EdgeInsets.all(5),
                child: Icon(
                  Icons.arrow_back_rounded,
                  color: Colors.white,
                  size: 17,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          const Expanded(
            child: Text(
              'OFICINA & GARAGEM 3D',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Container(
            key: const Key('workshop_coins_badge'),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.amberAccent.withOpacity(0.14),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.amberAccent.withOpacity(0.45)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.monetization_on_rounded,
                  color: Colors.amberAccent,
                  size: 13,
                ),
                const SizedBox(width: 3),
                Text(
                  state.coinsLabel,
                  style: const TextStyle(
                    color: Colors.amberAccent,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          if (WorkshopEconomy.kDefaultInfiniteCoins) ...[
            const SizedBox(width: 4),
            InkWell(
              key: const Key('workshop_unlock_mode_toggle'),
              borderRadius: BorderRadius.circular(20),
              onTap: _toggleUnlockMode,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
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
                      size: 12,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      isPreview ? 'TODOS LIBERADOS' : 'MODO LOJA',
                      style: TextStyle(
                        color:
                            isPreview ? Colors.cyanAccent : Colors.amberAccent,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(width: 4),
          Material(
            color: Colors.white.withOpacity(0.08),
            borderRadius: BorderRadius.circular(7),
            child: InkWell(
              key: const Key('workshop_sync_catalog_btn'),
              borderRadius: BorderRadius.circular(7),
              onTap: _syncingCatalog ? null : () => unawaited(_syncCatalog()),
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: _syncingCatalog
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.8,
                          color: Colors.cyanAccent,
                        ),
                      )
                    : const Icon(
                        Icons.cloud_sync_rounded,
                        color: Colors.cyanAccent,
                        size: 17,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewColumn() {
    final showRadio = _activeTab == _WorkshopTab.radio;
    final radio = _focusedRadio;
    final activeRadio = RadioCatalog.byId(_radioState.selectedRadioId) ??
        RadioCatalog.defaultRadios.first;
    final activeRange = _radioState.effectiveRangeFor(activeRadio.id);
    final battery = _battery;
    final gps = _gps;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Workshop3dPreview(
            subject: showRadio ? 'radio' : 'drone',
            droneModel: _focusedModel,
            tuning: _tuning,
            radioModel: radio,
            radioUpgradeLevel: _radioState.upgradeLevelFor(radio.id),
          ),
        ),
        const SizedBox(height: 5),
        Container(
          key: const Key('workshop_preview_summary'),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.30),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: Colors.white.withOpacity(0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _focusedModel.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 1),
              Row(
                children: [
                  const Icon(
                    Icons.settings_input_antenna_rounded,
                    color: Colors.cyanAccent,
                    size: 11,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${activeRadio.name} · ${activeRange.round()}m',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.72),
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Expanded(
                    child: _buildPreviewChip(
                      icon: Icons.battery_charging_full_rounded,
                      label: '${battery.cellCount}S · ${battery.name}',
                      color: Colors.greenAccent,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _buildPreviewChip(
                      icon: Icons.gps_fixed_rounded,
                      label: gps.name,
                      color: Colors.cyanAccent,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPreviewChip({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.40)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 3),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 8,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInspectorColumn(WorkshopState state) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTabs(),
          const SizedBox(height: 5),
          Expanded(child: _buildActiveTabContent(state)),
        ],
      ),
    );
  }

  Widget _buildTabs() {
    Widget buildTab({
      required Key key,
      required String label,
      required IconData icon,
      required _WorkshopTab tab,
    }) {
      final active = _activeTab == tab;
      return Expanded(
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(7),
          onTap: () => setState(() => _activeTab = tab),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              color: active
                  ? Colors.cyanAccent.withOpacity(0.18)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: active
                    ? Colors.cyanAccent.withOpacity(0.65)
                    : Colors.transparent,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 13,
                  color: active ? Colors.cyanAccent : Colors.white60,
                ),
                const SizedBox(height: 1),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: active ? Colors.cyanAccent : Colors.white60,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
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
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        children: [
          buildTab(
            key: const Key('workshop_tab_model'),
            label: 'DRONES',
            icon: Icons.airplanemode_active_rounded,
            tab: _WorkshopTab.model,
          ),
          const SizedBox(width: 2),
          buildTab(
            key: const Key('workshop_tab_visual'),
            label: 'VISUAL',
            icon: Icons.palette_rounded,
            tab: _WorkshopTab.visual,
          ),
          const SizedBox(width: 2),
          buildTab(
            key: const Key('workshop_tab_parts'),
            label: 'PEÇAS',
            icon: Icons.memory_rounded,
            tab: _WorkshopTab.parts,
          ),
          const SizedBox(width: 2),
          buildTab(
            key: const Key('workshop_tab_radio'),
            label: 'RÁDIO',
            icon: Icons.settings_input_antenna_rounded,
            tab: _WorkshopTab.radio,
          ),
          const SizedBox(width: 2),
          buildTab(
            key: const Key('workshop_tab_tuning'),
            label: 'TUNING',
            icon: Icons.tune_rounded,
            tab: _WorkshopTab.tuning,
          ),
        ],
      ),
    );
  }

  Widget _buildActiveTabContent(WorkshopState state) {
    return switch (_activeTab) {
      _WorkshopTab.model => _buildDronesTab(state),
      _WorkshopTab.visual => _buildVisualTab(),
      _WorkshopTab.parts => _buildPartsTab(),
      _WorkshopTab.radio => _buildRadioTab(),
      _WorkshopTab.tuning => _buildTuningTab(),
    };
  }

  Widget _buildDronesTab(WorkshopState state) {
    final model = _focusedModel;
    final isEquipped = state.selectedDroneModelId == model.id;
    final isUnlocked = state.isUnlocked(model);
    final isCampaignUnlocked =
        widget.records.isDroneUnlockedInCampaign(model.id) ||
            state.allDronesUnlocked ||
            isUnlocked;
    final canBuy = isCampaignUnlocked && state.canPurchase(model);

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
    } else if (!isCampaignUnlocked) {
      actionLabel =
          '🔒 ${CampaignCatalog.requirementFor(model.id).describeRequirement()}';
      actionBg = Colors.amberAccent.withOpacity(0.14);
      actionFg = Colors.amberAccent;
      onAction = () => _showSnack(
            CampaignCatalog.requirementFor(model.id).describeRequirement(),
            backgroundColor: Colors.amber.shade800,
          );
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
        _buildFocusedDroneSummary(model, state),
        const SizedBox(height: 4),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.03),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: Colors.white.withOpacity(0.08)),
            ),
            child: ListView.separated(
              padding: const EdgeInsets.all(4),
              itemCount: WorkshopCatalog.all.length,
              separatorBuilder: (_, __) => const SizedBox(height: 4),
              itemBuilder: (context, index) {
                final item = WorkshopCatalog.all[index];
                return _buildDroneCard(item, state);
              },
            ),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 32,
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
                borderRadius: BorderRadius.circular(8),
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
                fontSize: 11,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFocusedDroneSummary(DroneModel model, WorkshopState state) {
    final ledColor = _parseHex(model.defaultLedHex);
    final armColor = _parseHex(model.defaultArmHex, fallback: Colors.blueGrey);
    final isEquipped = state.selectedDroneModelId == model.id;
    final previewStats = DroneStatsCalculator.forModel(model, tuning: _tuning);
    final baseline = _equippedBaselineStats;
    final showDelta = previewStats != baseline;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: ledColor.withOpacity(0.08),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: ledColor.withOpacity(0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: ledColor.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: ledColor.withOpacity(0.60)),
                ),
                child: Center(
                  child: SizedBox(
                    width: 21,
                    height: 21,
                    child: CustomPaint(
                      painter: _DroneSilhouettePainter(
                        frameType: model.frameType,
                        ledColor: ledColor,
                        armColor: armColor,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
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
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      _chassisLabel(model.frameType),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.cyanAccent.withOpacity(0.85),
                        fontSize: 8.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (isEquipped)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.cyanAccent.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'EQUIPADO',
                    style: TextStyle(
                      color: Colors.cyanAccent,
                      fontSize: 8,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          _buildStatBar(
            'Velocidade',
            previewStats.speed,
            Colors.cyanAccent,
            previousValue: showDelta ? baseline.speed : null,
          ),
          _buildStatBar(
            'Agilidade',
            previewStats.agility,
            Colors.purpleAccent,
            previousValue: showDelta ? baseline.agility : null,
          ),
          _buildStatBar(
            'Autonomia',
            previewStats.endurance,
            Colors.greenAccent,
            previousValue: showDelta ? baseline.endurance : null,
          ),
          _buildStatBar(
            'Estabilidade',
            previewStats.stability,
            Colors.amberAccent,
            previousValue: showDelta ? baseline.stability : null,
          ),
        ],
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
        borderRadius: BorderRadius.circular(8),
        onTap: () => _focusModel(model),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          decoration: BoxDecoration(
            color: isFocused
                ? ledColor.withOpacity(0.14)
                : Colors.white.withOpacity(0.035),
            borderRadius: BorderRadius.circular(8),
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
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: ledColor.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: ledColor.withOpacity(0.65)),
                ),
                child: Center(
                  child: SizedBox(
                    width: 19,
                    height: 19,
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
              const SizedBox(width: 6),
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
                        fontSize: 10.5,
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
                        fontSize: 8.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: statusColor.withOpacity(0.50),
                      ),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (futurePriceHint != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      futurePriceHint,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.48),
                        fontSize: 8,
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

  Widget _buildVisualTab() {
    const motorColors = <int>[
      0xFF90A4AE,
      0xFF42A5F5,
      0xFFFF7043,
      0xFF4CAF50,
      0xFFD8E2EC,
      0xFFC04DFF,
    ];
    const propColors = <int>[
      0xFF263238,
      0xFF66BB6A,
      0xFFFFA726,
      0xFF455A64,
      0xFF00E5FF,
      0xFFB388FF,
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionLabel('BRAÇOS / CHASSI'),
          Wrap(
            spacing: 7,
            runSpacing: 5,
            children: [
              for (final hex in DroneTuning.armPalette)
                _buildColorSwatch(
                  color: _parseHex(hex),
                  selected: _tuning.armColorHex == hex,
                  onTap: () =>
                      _updateTuning(_tuning.copyWith(armColorHex: hex)),
                ),
            ],
          ),
          _sectionLabel('LEDS'),
          Wrap(
            spacing: 7,
            runSpacing: 5,
            children: [
              for (final hex in DroneTuning.ledPalette)
                _buildColorSwatch(
                  color: _parseHex(hex),
                  selected: _tuning.ledColorHex == hex,
                  onTap: () =>
                      _updateTuning(_tuning.copyWith(ledColorHex: hex)),
                ),
            ],
          ),
          _sectionLabel('MOTORES (COR)'),
          Wrap(
            spacing: 7,
            runSpacing: 5,
            children: [
              for (final value in motorColors)
                _buildColorSwatch(
                  color: _colorFromInt(value),
                  selected: _tuning.motorColorHex == value,
                  onTap: () =>
                      _updateTuning(_tuning.copyWith(motorColorHex: value)),
                ),
            ],
          ),
          _sectionLabel('HÉLICES (COR)'),
          Wrap(
            spacing: 7,
            runSpacing: 5,
            children: [
              for (final value in propColors)
                _buildColorSwatch(
                  color: _colorFromInt(value),
                  selected: _tuning.propellerColorHex == value,
                  onTap: () =>
                      _updateTuning(_tuning.copyWith(propellerColorHex: value)),
                ),
            ],
          ),
          _sectionLabel('ADESIVOS / DECALS'),
          for (final decal in WorkshopPartsCatalog.decals)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _buildDecalCard(decal),
            ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const Key('workshop_restore_visual_btn'),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                minimumSize: const Size(0, 24),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: _restoreVisualOnly,
              icon: const Icon(
                Icons.restore_rounded,
                size: 14,
                color: Colors.cyanAccent,
              ),
              label: const Text(
                'Restaurar somente visual',
                style: TextStyle(color: Colors.cyanAccent, fontSize: 9),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDecalCard(DecalStyle decal) {
    final equipped = _tuning.decalId == decal.id;
    final usable = _state.isPartOwned(decal.id) || _state.allDronesUnlocked;
    final accent = _colorFromInt(decal.defaultAccentHex);
    final status = equipped
        ? 'EQUIPADO'
        : usable
            ? 'EQUIPAR'
            : 'COMPRAR ${decal.priceCoins} 🪙';
    final statusColor = equipped
        ? Colors.cyanAccent
        : usable
            ? Colors.greenAccent
            : Colors.amberAccent;

    return Material(
      color:
          equipped ? accent.withOpacity(0.14) : Colors.white.withOpacity(0.03),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        key: Key('workshop_decal_${decal.id}'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => unawaited(_equipDecal(decal)),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: equipped
                  ? accent.withOpacity(0.75)
                  : Colors.white.withOpacity(0.08),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 15,
                height: 15,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  decal.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                status,
                style: TextStyle(
                  color: statusColor,
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPartsTab() {
    final motor = WorkshopPartsCatalog.motorById(_tuning.motorPartId) ??
        WorkshopPartsCatalog.defaultMotors.first;
    final propeller =
        WorkshopPartsCatalog.propellerById(_tuning.propellerPartId) ??
            WorkshopPartsCatalog.defaultPropellers.first;
    final camera = WorkshopPartsCatalog.cameraById(_tuning.cameraPartId) ??
        WorkshopPartsCatalog.defaultCameras.first;
    final battery = WorkshopPartsCatalog.batteryById(_tuning.batteryPartId) ??
        WorkshopPartsCatalog.defaultBatteries.first;
    final gps = WorkshopPartsCatalog.gpsModuleById(_tuning.gpsPartId) ??
        WorkshopPartsCatalog.defaultGpsModules.first;

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionLabel('MOTORES'),
          for (final part in WorkshopPartsCatalog.motors)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _buildPartCard(
                key: Key('workshop_motor_${part.id}'),
                icon: Icons.memory_rounded,
                title: part.name,
                subtitle:
                    '${_signedPercent(part.thrustMultiplier - 1)} empuxo · '
                    '${_signedPercent(part.batteryDrainMultiplier - 1)} consumo',
                equipped: motor.id == part.id,
                owned: _state.isPartOwned(part.id) || _state.allDronesUnlocked,
                price: part.priceCoins,
                onTap: () => unawaited(
                  _usePart(
                    partId: part.id,
                    price: part.priceCoins,
                    apply: () => _tuning.copyWith(
                      motorPartId: part.id,
                      motorColorHex: part.defaultColorHex,
                    ),
                  ),
                ),
              ),
            ),
          _sectionLabel('HÉLICES'),
          for (final part in WorkshopPartsCatalog.propellers)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _buildPartCard(
                key: Key('workshop_prop_${part.id}'),
                icon: Icons.toys_rounded,
                title: part.name,
                subtitle: '${part.bladeCount} pás · '
                    '${_signedPercent(part.thrustMultiplier - 1)} empuxo · '
                    '${_signedPercent(part.stabilityMultiplier - 1)} estab.',
                equipped: propeller.id == part.id,
                owned: _state.isPartOwned(part.id) || _state.allDronesUnlocked,
                price: part.priceCoins,
                onTap: () => unawaited(
                  _usePart(
                    partId: part.id,
                    price: part.priceCoins,
                    apply: () => _tuning.copyWith(
                      propellerPartId: part.id,
                      propellerColorHex: part.defaultColorHex,
                    ),
                  ),
                ),
              ),
            ),
          _sectionLabel('CÂMERA / LENTE'),
          for (final part in WorkshopPartsCatalog.cameras)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _buildPartCard(
                key: Key('workshop_camera_${part.id}'),
                icon: Icons.videocam_rounded,
                title: part.name,
                subtitle: 'FOV +${part.fovBonusDeg.round()}° · '
                    'ruído -${(part.noiseReduction * 100).round()}%',
                equipped: camera.id == part.id,
                owned: _state.isPartOwned(part.id) || _state.allDronesUnlocked,
                price: part.priceCoins,
                onTap: () => unawaited(
                  _usePart(
                    partId: part.id,
                    price: part.priceCoins,
                    apply: () => _tuning.copyWith(cameraPartId: part.id),
                  ),
                ),
              ),
            ),
          _sectionLabel('BATERIAS'),
          for (final part in WorkshopPartsCatalog.batteries)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _buildPartCard(
                key: Key('workshop_battery_${part.id}'),
                icon: Icons.battery_charging_full_rounded,
                accentColor: _parseHex(
                  part.defaultColorHex,
                  fallback: Colors.greenAccent,
                ),
                title: part.name,
                subtitle: '${part.cellCount}S · '
                    'Auton. ${(part.capacityMultiplier * 100).round()}% · '
                    'Desc. ${(part.dischargeMultiplier * 100).round()}% · '
                    '${_signedGrams(part.massGrams)}',
                equipped: battery.id == part.id,
                owned: _state.isPartOwned(part.id) || _state.allDronesUnlocked,
                price: part.priceCoins,
                onTap: () => unawaited(
                  _usePart(
                    partId: part.id,
                    price: part.priceCoins,
                    apply: () => _tuning.copyWith(batteryPartId: part.id),
                  ),
                ),
              ),
            ),
          _sectionLabel('MÓDULOS DE GPS'),
          for (final part in WorkshopPartsCatalog.gpsModules)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _buildPartCard(
                key: Key('workshop_gps_${part.id}'),
                icon: Icons.gps_fixed_rounded,
                accentColor: _parseHex(
                  part.defaultColorHex,
                  fallback: Colors.cyanAccent,
                ),
                title: part.name,
                subtitle: '±${_formatMeters(part.positionAccuracyM)}m · '
                    'Estab. ${_signedPercent(part.stabilityMultiplier - 1)} · '
                    'Vento ${_signedPercent(-part.windRejection)} · '
                    'Anti-falha ${(part.failureResistance * 100).round()}%',
                equipped: gps.id == part.id,
                owned: _state.isPartOwned(part.id) || _state.allDronesUnlocked,
                price: part.priceCoins,
                onTap: () => unawaited(
                  _usePart(
                    partId: part.id,
                    price: part.priceCoins,
                    apply: () => _tuning.copyWith(gpsPartId: part.id),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPartCard({
    required Key key,
    required IconData icon,
    required String title,
    required String subtitle,
    required bool equipped,
    required bool owned,
    required int price,
    required VoidCallback onTap,
    Color? accentColor,
  }) {
    final accent = accentColor ?? Colors.cyanAccent;
    final status = equipped
        ? 'EQUIPADO'
        : owned
            ? 'POSSUÍDO'
            : 'COMPRAR $price 🪙';
    final statusColor = equipped
        ? accent
        : owned
            ? Colors.greenAccent
            : Colors.amberAccent;

    return Material(
      color:
          equipped ? accent.withOpacity(0.10) : Colors.white.withOpacity(0.03),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: equipped
                  ? accent.withOpacity(0.55)
                  : Colors.white.withOpacity(0.08),
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 15,
                color: equipped ? accent : Colors.white54,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.55),
                        fontSize: 8,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Text(
                status,
                style: TextStyle(
                  color: statusColor,
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRadioTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _sectionLabel('RÁDIOS DISPONÍVEIS'),
                for (final radio in RadioCatalog.radios)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: _buildRadioCard(radio),
                  ),
                const SizedBox(height: 4),
                _buildRadioUpgradeCard(),
                _sectionLabel('FUNÇÕES DESBLOQUEADAS'),
                _buildCapabilityChips(),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 32,
          child: _buildRadioActionButton(),
        ),
      ],
    );
  }

  Widget _buildRadioCard(RadioModel radio) {
    final selected = _radioState.selectedRadioId == radio.id;
    final focused = _focusedRadio.id == radio.id;
    final owned = _radioState.isOwned(radio.id);
    final level = _radioState.upgradeLevelFor(radio.id);
    final range = radio.rangeForLevel(level);
    final accent = _colorFromInt(radio.accentColorHex);
    final status = selected
        ? 'EQUIPADO'
        : (owned ? 'EQUIPAR' : 'COMPRAR ${radio.priceCoins} 🪙');
    final statusColor = selected
        ? Colors.cyanAccent
        : owned
            ? Colors.greenAccent
            : Colors.amberAccent;

    return Material(
      color:
          focused ? accent.withOpacity(0.12) : Colors.white.withOpacity(0.03),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        key: Key('workshop_radio_card_${radio.id}'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _focusedRadioId = radio.id),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: focused
                  ? accent.withOpacity(0.75)
                  : Colors.white.withOpacity(0.08),
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.settings_input_antenna_rounded,
                size: 15,
                color: accent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      radio.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Nv $level/${radio.maxUpgradeLevel} · ${range.round()}m',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.55),
                        fontSize: 8,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Text(
                status,
                style: TextStyle(
                  color: statusColor,
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRadioUpgradeCard() {
    final radio = _focusedRadio;
    final level = _radioState.upgradeLevelFor(radio.id);
    final maxLevel = radio.maxUpgradeLevel;
    final currentRange = radio.rangeForLevel(level);
    final nextRange = level < maxLevel ? radio.rangeForLevel(level + 1) : null;
    final cost = _radioState.nextUpgradeCostFor(radio.id);
    final owned = _radioState.isOwned(radio.id);
    final canUpgrade =
        owned && nextRange != null && cost != null && _state.canAfford(cost);
    final missing = cost == null ? 0 : math.max(0, cost - _state.coins);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.25),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: Colors.white.withOpacity(0.10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'ANTENA / ALCANCE · ${radio.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                'Nv $level/$maxLevel',
                style: const TextStyle(
                  color: Colors.cyanAccent,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: maxLevel <= 0 ? 0.0 : level / maxLevel,
              minHeight: 4,
              backgroundColor: Colors.white.withOpacity(0.10),
              valueColor: const AlwaysStoppedAnimation<Color>(
                Colors.cyanAccent,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            nextRange == null
                ? 'Teto de alcance atingido — evolua para o próximo rádio!'
                : 'Alcance atual ${currentRange.round()}m → próximo '
                    '${nextRange.round()}m',
            maxLines: 2,
            style: TextStyle(
              color: nextRange == null
                  ? Colors.amberAccent
                  : Colors.white.withOpacity(0.70),
              fontSize: 8.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (nextRange != null) ...[
            const SizedBox(height: 4),
            SizedBox(
              height: 28,
              child: ElevatedButton(
                key: const Key('workshop_radio_upgrade_btn'),
                onPressed:
                    canUpgrade ? () => unawaited(_upgradeFocusedRadio()) : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.cyanAccent,
                  disabledBackgroundColor: Colors.white.withOpacity(0.10),
                  foregroundColor: const Color(0xFF04131E),
                  disabledForegroundColor: Colors.white54,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
                child: Text(
                  !owned
                      ? 'RÁDIO NÃO POSSUÍDO'
                      : canUpgrade
                          ? 'MELHORAR ANTENA · $cost 🪙'
                          : 'FALTAM $missing 🪙',
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCapabilityChips() {
    final radio = _focusedRadio;
    final capabilities = <(RadioCapability, String)>[
      (RadioCapability.cameraControl, 'Câmera'),
      (RadioCapability.returnToHome, 'RTH'),
      (RadioCapability.flip360, 'Flip 360°'),
      (RadioCapability.barrelRoll, 'Barrel Roll'),
      (RadioCapability.powerFlip, 'Power-Flip'),
      (RadioCapability.dualRates, 'Turbo'),
      (RadioCapability.autoHover, 'Auto-Hover'),
    ];
    final unlocked = [
      for (final entry in capabilities)
        if (radio.capabilities.contains(entry.$1)) entry.$2,
    ];
    if (unlocked.isEmpty) {
      return Text(
        'Rádio básico sem funções extras desbloqueadas.',
        style: TextStyle(
          color: Colors.white.withOpacity(0.55),
          fontSize: 8.5,
        ),
      );
    }
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final label in unlocked)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.cyanAccent.withOpacity(0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.cyanAccent.withOpacity(0.45)),
            ),
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.cyanAccent,
                fontSize: 8,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildRadioActionButton() {
    final radio = _focusedRadio;
    final selected = _radioState.selectedRadioId == radio.id;
    final owned = _radioState.isOwned(radio.id);
    final canBuy = _state.canAfford(radio.priceCoins);

    late final String label;
    late final Color background;
    late final Color foreground;
    final VoidCallback? onPressed;

    if (selected) {
      label = 'RÁDIO EQUIPADO';
      background = Colors.cyanAccent.withOpacity(0.22);
      foreground = Colors.cyanAccent;
      onPressed = null;
    } else if (owned) {
      label = 'EQUIPAR RÁDIO';
      background = Colors.cyanAccent;
      foreground = const Color(0xFF04131E);
      onPressed = () => unawaited(_handleRadioAction());
    } else if (canBuy) {
      label = 'COMPRAR · ${radio.priceCoins} 🪙';
      background = Colors.amberAccent;
      foreground = const Color(0xFF1F1400);
      onPressed = () => unawaited(_handleRadioAction());
    } else {
      label = 'FALTAM ${radio.priceCoins - _state.coins} 🪙';
      background = Colors.white.withOpacity(0.10);
      foreground = Colors.white54;
      onPressed = null;
    }

    return ElevatedButton(
      key: const Key('workshop_radio_action_btn'),
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: background,
        disabledBackgroundColor: background,
        foregroundColor: foreground,
        disabledForegroundColor: foreground,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: selected
                ? Colors.cyanAccent.withOpacity(0.6)
                : Colors.transparent,
          ),
        ),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  Widget _buildTuningTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              _buildBadge(
                label: 'Salvo neste drone',
                icon: Icons.save_rounded,
                color: Colors.cyanAccent,
              ),
              _buildBadge(
                label: 'Rádio: Global',
                icon: Icons.settings_input_antenna_rounded,
                color: Colors.amberAccent,
              ),
            ],
          ),
          const SizedBox(height: 4),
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
          const SizedBox(height: 2),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const Key('workshop_tuning_reset_btn'),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                minimumSize: const Size(0, 24),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () => _updateTuning(const DroneTuning()),
              icon: const Icon(
                Icons.restart_alt_rounded,
                size: 14,
                color: Colors.cyanAccent,
              ),
              label: const Text(
                'Redefinir tudo',
                style: TextStyle(color: Colors.cyanAccent, fontSize: 9),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBadge({
    required String label,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 8.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 3),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 8.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  Widget _buildColorSwatch({
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? Colors.white : Colors.white24,
            width: selected ? 2.4 : 1.0,
          ),
          boxShadow: selected
              ? [BoxShadow(color: color.withOpacity(0.7), blurRadius: 7)]
              : null,
        ),
      ),
    );
  }

  BatteryPart get _battery =>
      WorkshopPartsCatalog.batteryById(_tuning.batteryPartId) ??
      WorkshopPartsCatalog.defaultBatteries.first;

  GpsPart get _gps =>
      WorkshopPartsCatalog.gpsModuleById(_tuning.gpsPartId) ??
      WorkshopPartsCatalog.defaultGpsModules.first;

  String _signedPercent(double value) {
    final percent = (value * 100).round();
    return '${percent >= 0 ? '+' : ''}$percent%';
  }

  String _signedGrams(double grams) {
    final rounded = grams.round();
    return '${rounded >= 0 ? '+' : ''}${rounded}g';
  }

  String _formatMeters(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    final fixed = value.toStringAsFixed(2);
    return fixed.endsWith('0') ? fixed.substring(0, fixed.length - 1) : fixed;
  }

  Widget _buildStatBar(
    String label,
    double value,
    Color color, {
    double? previousValue,
  }) {
    final clamped = value.clamp(0.0, 1.0);
    final percent = (clamped * 100).round();
    final previousPercent = previousValue == null
        ? null
        : (previousValue.clamp(0.0, 1.0) * 100).round();
    final showDelta = previousPercent != null && previousPercent != percent;
    final valueLabel = showDelta ? '$previousPercent→$percent' : '$percent';
    return Row(
      key: Key('workshop_stat_$label'),
      children: [
        SizedBox(
          width: 62,
          child: Text(
            label,
            style: TextStyle(
              color: Colors.white.withOpacity(0.72),
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: clamped,
              minHeight: 4,
              backgroundColor: Colors.white.withOpacity(0.10),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ),
        const SizedBox(width: 4),
        SizedBox(
          width: showDelta ? 48 : 24,
          child: Text(
            valueLabel,
            textAlign: TextAlign.right,
            style: TextStyle(
              color: color,
              fontSize: showDelta ? 8 : 9,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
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
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Text(
              valueText,
              style: const TextStyle(
                color: Colors.cyanAccent,
                fontSize: 9.5,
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
      final bodyW =
          frameType == DroneFrameType.cinema ? radius * 0.50 : radius * 0.34;
      final bodyH =
          frameType == DroneFrameType.freestyle ? radius * 0.76 : radius * 0.56;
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
