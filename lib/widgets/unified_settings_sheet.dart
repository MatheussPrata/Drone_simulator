import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:drone_simulator/models/control_settings.dart';
import 'package:drone_simulator/models/time_of_day_preset.dart';
import 'package:drone_simulator/models/weather_profile.dart';
import 'package:drone_simulator/services/records_repository.dart';
import 'package:drone_simulator/simulation/quadrotor_physics_6dof.dart';

/// Painel reutilizável de ajustes agrupando Controles/Modo de Stick,
/// Áudio/Mixer, Acro/Rates, Clima/Iluminação e Backup JSON.
///
/// O mesmo componente pode ser aberto pela Home, pelo MapSettingsModal e pelo
/// PauseMenuOverlay. O [keyPrefix] garante compatibilidade com as keys já
/// utilizadas nos testes (ex.: `home_weather_windy`, `home_stick_mode1`).
class UnifiedSettingsSheet extends StatefulWidget {
  final String keyPrefix;
  final String title;

  final ControlSettings controlSettings;
  final ValueChanged<ControlSettings> onControlSettingsChanged;

  final WeatherProfile weatherProfile;
  final ValueChanged<WeatherProfile> onWeatherProfileChanged;

  final TimeOfDayPreset timeOfDay;
  final ValueChanged<TimeOfDayPreset>? onTimeOfDayChanged;

  final AcroSettings acroSettings;
  final ValueChanged<AcroSettings>? onAcroSettingsChanged;

  final RecordsRepository? records;
  final VoidCallback? onClose;
  final bool showCloseButton;

  const UnifiedSettingsSheet({
    super.key,
    this.keyPrefix = 'unified',
    this.title = 'Ajustes Unificados',
    required this.controlSettings,
    required this.onControlSettingsChanged,
    required this.weatherProfile,
    required this.onWeatherProfileChanged,
    this.timeOfDay = TimeOfDayPreset.day,
    this.onTimeOfDayChanged,
    this.acroSettings = const AcroSettings(),
    this.onAcroSettingsChanged,
    this.records,
    this.onClose,
    this.showCloseButton = true,
  });

  /// Exibe o painel como BottomSheet estilizado.
  static Future<void> show(
    BuildContext context, {
    String keyPrefix = 'unified',
    String title = 'Ajustes Unificados',
    required ControlSettings controlSettings,
    required ValueChanged<ControlSettings> onControlSettingsChanged,
    required WeatherProfile weatherProfile,
    required ValueChanged<WeatherProfile> onWeatherProfileChanged,
    TimeOfDayPreset timeOfDay = TimeOfDayPreset.day,
    ValueChanged<TimeOfDayPreset>? onTimeOfDayChanged,
    AcroSettings acroSettings = const AcroSettings(),
    ValueChanged<AcroSettings>? onAcroSettingsChanged,
    RecordsRepository? records,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => UnifiedSettingsSheet(
        keyPrefix: keyPrefix,
        title: title,
        controlSettings: controlSettings,
        onControlSettingsChanged: onControlSettingsChanged,
        weatherProfile: weatherProfile,
        onWeatherProfileChanged: onWeatherProfileChanged,
        timeOfDay: timeOfDay,
        onTimeOfDayChanged: onTimeOfDayChanged,
        acroSettings: acroSettings,
        onAcroSettingsChanged: onAcroSettingsChanged,
        records: records,
        onClose: () => Navigator.of(ctx).maybePop(),
      ),
    );
  }

  @override
  State<UnifiedSettingsSheet> createState() => _UnifiedSettingsSheetState();
}

class _UnifiedSettingsSheetState extends State<UnifiedSettingsSheet> {
  late ControlSettings _controlSettings;
  late WeatherProfile _weatherProfile;
  late TimeOfDayPreset _timeOfDay;
  late AcroSettings _acroSettings;

  String _key(String suffix) => '${widget.keyPrefix}_$suffix';

  @override
  void initState() {
    super.initState();
    _controlSettings = widget.controlSettings;
    _weatherProfile = widget.weatherProfile;
    _timeOfDay = widget.timeOfDay;
    _acroSettings = widget.acroSettings;
  }

  @override
  void didUpdateWidget(covariant UnifiedSettingsSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controlSettings != oldWidget.controlSettings) {
      _controlSettings = widget.controlSettings;
    }
    if (widget.weatherProfile != oldWidget.weatherProfile) {
      _weatherProfile = widget.weatherProfile;
    }
    if (widget.timeOfDay != oldWidget.timeOfDay) {
      _timeOfDay = widget.timeOfDay;
    }
    if (widget.acroSettings != oldWidget.acroSettings) {
      _acroSettings = widget.acroSettings;
    }
  }

  void _applyControl(ControlSettings updated) {
    setState(() => _controlSettings = updated);
    widget.onControlSettingsChanged(updated);
  }

  void _applyWeather(WeatherProfile updated) {
    setState(() => _weatherProfile = updated);
    widget.onWeatherProfileChanged(updated);
  }

  void _applyAcro(AcroSettings updated) {
    setState(() => _acroSettings = updated);
    widget.onAcroSettingsChanged?.call(updated);
  }

  void _applyTimeOfDay(TimeOfDayPreset preset) {
    if (_timeOfDay == preset) return;
    setState(() => _timeOfDay = preset);
    widget.onTimeOfDayChanged?.call(preset);
  }

  Future<void> _exportBackup() async {
    final records = widget.records;
    if (records == null) return;
    final json = records.exportBackupJson();
    await Clipboard.setData(ClipboardData(text: json));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Backup JSON copiado para a área de transferência.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _importBackup() async {
    final records = widget.records;
    if (records == null) return;
    final textController = TextEditingController();
    final rawJson = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF141B24),
        title: const Text(
          'Importar Backup JSON',
          style: TextStyle(color: Colors.cyanAccent, fontSize: 15),
        ),
        content: SizedBox(
          width: 380,
          child: TextField(
            key: Key(_key('import_backup_textfield')),
            controller: textController,
            maxLines: 5,
            style: const TextStyle(color: Colors.white, fontSize: 11),
            decoration: const InputDecoration(
              hintText: 'Cole aqui o JSON exportado...',
              hintStyle: TextStyle(color: Colors.white38),
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            key: Key(_key('btn_confirm_import_backup')),
            onPressed: () => Navigator.of(dialogCtx).pop(textController.text),
            child: const Text('Importar'),
          ),
        ],
      ),
    );
    textController.dispose();
    if (rawJson == null || rawJson.trim().isEmpty) return;
    try {
      await records.importBackupJson(rawJson);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Backup restaurado com sucesso!'),
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Falha ao importar backup: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        key: Key(_key('unified_settings_sheet')),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height - 28,
        ),
        margin: const EdgeInsets.all(14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF141B24).withOpacity(0.97),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.lightBlueAccent.withOpacity(0.6)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.tune_rounded,
                    color: Colors.lightBlueAccent, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.lightBlueAccent,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (widget.showCloseButton)
                  IconButton(
                    key: Key(_key('settings_close_button')),
                    onPressed: widget.onClose ??
                        () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.close, color: Colors.white70),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionTitle('CLIMA & MODO REALISTA', Colors.lightBlueAccent),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final preset in WeatherPreset.values)
                          _choiceChip(
                            key: Key(_key('weather_${preset.name}')),
                            label: preset.labelPt,
                            selected: _weatherProfile.preset == preset,
                            onTap: () => _applyWeather(
                              WeatherProfile.forPreset(
                                preset,
                                realisticFailuresEnabled:
                                    _weatherProfile.realisticFailuresEnabled,
                                gpsLossEnabled: _weatherProfile.gpsLossEnabled,
                                criticalBatteryRthEnabled: _weatherProfile
                                    .criticalBatteryRthEnabled,
                              ),
                            ),
                          ),
                      ],
                    ),
                    SwitchListTile(
                      key: Key(_key('realistic_failures_switch')),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Modo Realista (Falhas Ativas)',
                        style: TextStyle(color: Colors.white, fontSize: 12),
                      ),
                      value: _weatherProfile.realisticFailuresEnabled,
                      activeColor: Colors.orangeAccent,
                      onChanged: (v) => _applyWeather(
                        _weatherProfile.copyWith(
                          realisticFailuresEnabled: v,
                        ),
                      ),
                    ),
                    if (_weatherProfile.realisticFailuresEnabled) ...[
                      SwitchListTile(
                        key: Key(_key('gps_loss_switch')),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Perda de GPS (Voo Manual)',
                          style:
                              TextStyle(color: Colors.white70, fontSize: 11.5),
                        ),
                        value: _weatherProfile.gpsLossEnabled,
                        activeColor: Colors.amberAccent,
                        onChanged: (v) => _applyWeather(
                          _weatherProfile.copyWith(gpsLossEnabled: v),
                        ),
                      ),
                      SwitchListTile(
                        key: Key(_key('critical_battery_rth_switch')),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Bateria Crítica → RTH Automático',
                          style:
                              TextStyle(color: Colors.white70, fontSize: 11.5),
                        ),
                        value: _weatherProfile.criticalBatteryRthEnabled,
                        activeColor: Colors.redAccent,
                        onChanged: (v) => _applyWeather(
                          _weatherProfile.copyWith(
                            criticalBatteryRthEnabled: v,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    _sectionTitle('ILUMINAÇÃO / HORA DO DIA', Colors.lightBlueAccent),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final preset in TimeOfDayPreset.values)
                          _choiceChip(
                            key: Key(_key('light_${preset.name}')),
                            label: preset.labelPt,
                            selected: _timeOfDay == preset,
                            onTap: () => _applyTimeOfDay(preset),
                          ),
                      ],
                    ),
                    const Divider(color: Colors.white12, height: 18),
                    _sectionTitle('CONTROLES / MODO DE ALAVANCA', Colors.cyanAccent),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final mode in StickMode.values)
                          _choiceChip(
                            key: Key(_key('stick_${mode.name}')),
                            label: mode.labelPt,
                            selected: _controlSettings.stickMode == mode,
                            onTap: () => _applyControl(
                              _controlSettings.copyWith(stickMode: mode),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _controlSettings.stickMode.descriptionPt,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 10.5,
                      ),
                    ),
                    _sliderRow(
                      sliderKey: Key(_key('stick_size_slider')),
                      label: 'Tamanho da Alavanca',
                      valueText:
                          '${(_controlSettings.joystickSizeScale * 100).round()}%',
                      value: _controlSettings.joystickSizeScale,
                      min: ControlSettings.minJoystickSizeScale,
                      max: ControlSettings.maxJoystickSizeScale,
                      onChanged: (v) => _applyControl(
                        _controlSettings.copyWith(joystickSizeScale: v),
                      ),
                    ),
                    _sliderRow(
                      sliderKey: Key(_key('stick_opacity_slider')),
                      label: 'Opacidade da Alavanca',
                      valueText:
                          '${(_controlSettings.joystickOpacity * 100).round()}%',
                      value: _controlSettings.joystickOpacity,
                      min: ControlSettings.minJoystickOpacity,
                      max: ControlSettings.maxJoystickOpacity,
                      onChanged: (v) => _applyControl(
                        _controlSettings.copyWith(joystickOpacity: v),
                      ),
                    ),
                    _sliderRow(
                      sliderKey: Key(_key('stick_deadzone_slider')),
                      label: 'Zona Morta',
                      valueText:
                          '${(_controlSettings.deadzone * 100).round()}%',
                      value: _controlSettings.deadzone,
                      min: ControlSettings.minDeadzone,
                      max: ControlSettings.maxDeadzone,
                      onChanged: (v) => _applyControl(
                        _controlSettings.copyWith(deadzone: v),
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _filterChip(
                          key: Key(_key('invert_throttle')),
                          label: 'Inv. Acelerador',
                          selected: _controlSettings.invertThrottle,
                          onSelected: (v) => _applyControl(
                            _controlSettings.copyWith(invertThrottle: v),
                          ),
                        ),
                        _filterChip(
                          key: Key(_key('invert_yaw')),
                          label: 'Inv. Guinada',
                          selected: _controlSettings.invertYaw,
                          onSelected: (v) => _applyControl(
                            _controlSettings.copyWith(invertYaw: v),
                          ),
                        ),
                        _filterChip(
                          key: Key(_key('invert_pitch')),
                          label: 'Inv. Arfagem',
                          selected: _controlSettings.invertPitch,
                          onSelected: (v) => _applyControl(
                            _controlSettings.copyWith(invertPitch: v),
                          ),
                        ),
                        _filterChip(
                          key: Key(_key('invert_roll')),
                          label: 'Inv. Rolagem',
                          selected: _controlSettings.invertRoll,
                          onSelected: (v) => _applyControl(
                            _controlSettings.copyWith(invertRoll: v),
                          ),
                        ),
                      ],
                    ),
                    const Divider(color: Colors.white12, height: 18),
                    _sectionTitle('ÁUDIO / MIXER', Colors.amberAccent),
                    const SizedBox(height: 6),
                    _sliderRow(
                      sliderKey: Key(_key('audio_motors_slider')),
                      label: 'Motores',
                      valueText:
                          '${(_controlSettings.audioMixer.motorsVolume * 100).round()}%',
                      value: _controlSettings.audioMixer.motorsVolume,
                      min: 0.0,
                      max: 1.0,
                      onChanged: (v) => _applyControl(
                        _controlSettings.copyWith(
                          audioMixer: _controlSettings.audioMixer
                              .copyWith(motorsVolume: v),
                        ),
                      ),
                    ),
                    _sliderRow(
                      sliderKey: Key(_key('audio_effects_slider')),
                      label: 'Efeitos/HUD',
                      valueText:
                          '${(_controlSettings.audioMixer.effectsVolume * 100).round()}%',
                      value: _controlSettings.audioMixer.effectsVolume,
                      min: 0.0,
                      max: 1.0,
                      onChanged: (v) => _applyControl(
                        _controlSettings.copyWith(
                          audioMixer: _controlSettings.audioMixer
                              .copyWith(effectsVolume: v),
                        ),
                      ),
                    ),
                    _sliderRow(
                      sliderKey: Key(_key('audio_ambient_slider')),
                      label: 'Ambiente',
                      valueText:
                          '${(_controlSettings.audioMixer.ambientVolume * 100).round()}%',
                      value: _controlSettings.audioMixer.ambientVolume,
                      min: 0.0,
                      max: 1.0,
                      onChanged: (v) => _applyControl(
                        _controlSettings.copyWith(
                          audioMixer: _controlSettings.audioMixer
                              .copyWith(ambientVolume: v),
                        ),
                      ),
                    ),
                    SwitchListTile(
                      key: Key(_key('fpv_lens_switch')),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Lente FPV (Vinheta & Interferência)',
                        style: TextStyle(color: Colors.white, fontSize: 12),
                      ),
                      value: _controlSettings.visualEffects.fpvLensEffect,
                      activeColor: Colors.cyanAccent,
                      onChanged: (v) => _applyControl(
                        _controlSettings.copyWith(
                          visualEffects: _controlSettings.visualEffects
                              .copyWith(fpvLensEffect: v),
                        ),
                      ),
                    ),
                    SwitchListTile(
                      key: Key(_key('trails_switch')),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Rastro de Hélices / Voo',
                        style: TextStyle(color: Colors.white, fontSize: 12),
                      ),
                      value: _controlSettings.visualEffects.trailsEnabled,
                      activeColor: Colors.cyanAccent,
                      onChanged: (v) => _applyControl(
                        _controlSettings.copyWith(
                          visualEffects: _controlSettings.visualEffects
                              .copyWith(trailsEnabled: v),
                        ),
                      ),
                    ),
                    const Divider(color: Colors.white12, height: 18),
                    _sectionTitle('ACRO / TAXAS', Colors.deepPurpleAccent),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final preset in AcroRatePreset.values)
                          _choiceChip(
                            key: Key(_key('acro_preset_${preset.name}')),
                            label: _acroPresetLabel(preset),
                            selected: _acroSettings.preset == preset,
                            onTap: () => _applyAcro(
                              // Acro Puro: padrões do preset vencem as
                              // preferências atuais (sem assistência).
                              AcroSettings.forPreset(
                                preset,
                                fpvUptiltDeg: preset == AcroRatePreset.pureAcro
                                    ? null
                                    : _acroSettings.fpvUptiltDeg,
                                coordinatedTurn:
                                    preset == AcroRatePreset.pureAcro
                                        ? null
                                        : _acroSettings.coordinatedTurn,
                                floatingJoysticks: _acroSettings.floatingJoysticks,
                                manualAcroThrottle:
                                    preset == AcroRatePreset.pureAcro
                                        ? null
                                        : _acroSettings.manualAcroThrottle,
                              ),
                            ),
                          ),
                      ],
                    ),
                    _sliderRow(
                      sliderKey: Key(_key('acro_rate_slider')),
                      label: 'Taxa Máx.',
                      valueText:
                          '${_acroSettings.maxRateDegPerSec.round()}°/s',
                      value: _acroSettings.maxRateDegPerSec.clamp(90.0, 900.0),
                      min: 90.0,
                      max: 900.0,
                      onChanged: (v) => _applyAcro(
                        _acroSettings.copyWith(maxRateDegPerSec: v),
                      ),
                    ),
                    SwitchListTile(
                      key: Key(_key('acro_coordinated_switch')),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Curva Coordenada',
                        style: TextStyle(color: Colors.white70, fontSize: 11.5),
                      ),
                      value: _acroSettings.coordinatedTurn,
                      activeColor: Colors.amberAccent,
                      onChanged: (v) => _applyAcro(
                        _acroSettings.copyWith(coordinatedTurn: v),
                      ),
                    ),
                    SwitchListTile(
                      key: Key(_key('acro_floating_sticks_switch')),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Sticks Flutuantes',
                        style: TextStyle(color: Colors.white70, fontSize: 11.5),
                      ),
                      value: _acroSettings.floatingJoysticks,
                      activeColor: Colors.amberAccent,
                      onChanged: (v) => _applyAcro(
                        _acroSettings.copyWith(floatingJoysticks: v),
                      ),
                    ),
                    SwitchListTile(
                      key: Key(_key('acro_manual_throttle_switch')),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Throttle Manual em Acro',
                        style: TextStyle(color: Colors.white70, fontSize: 11.5),
                      ),
                      value: _acroSettings.manualAcroThrottle,
                      activeColor: Colors.amberAccent,
                      onChanged: (v) => _applyAcro(
                        _acroSettings.copyWith(manualAcroThrottle: v),
                      ),
                    ),
                    const Divider(color: Colors.white12, height: 18),
                    _sectionTitle('BACKUP JSON (EXPORTAR / IMPORTAR)', Colors.greenAccent),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ElevatedButton.icon(
                          key: Key(_key('btn_export_backup')),
                          onPressed:
                              widget.records == null ? null : _exportBackup,
                          icon:
                              const Icon(Icons.copy_all_rounded, size: 15),
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                Colors.greenAccent.withOpacity(0.2),
                            foregroundColor: Colors.greenAccent,
                          ),
                          label: const Text(
                            'Exportar JSON',
                            style: TextStyle(fontSize: 11.5),
                          ),
                        ),
                        OutlinedButton.icon(
                          key: Key(_key('btn_import_backup')),
                          onPressed:
                              widget.records == null ? null : _importBackup,
                          icon:
                              const Icon(Icons.file_upload_outlined, size: 15),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.cyanAccent,
                            side: const BorderSide(color: Colors.cyanAccent),
                          ),
                          label: const Text(
                            'Importar JSON',
                            style: TextStyle(fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String text, Color color) {
    return Text(
      text,
      style: TextStyle(
        color: color,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.9,
      ),
    );
  }

  Widget _choiceChip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      key: key,
      label: Text(label, style: const TextStyle(fontSize: 10.5)),
      selected: selected,
      onSelected: (_) => onTap(),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _filterChip({
    required Key key,
    required String label,
    required bool selected,
    required ValueChanged<bool> onSelected,
  }) {
    return FilterChip(
      key: key,
      label: Text(label, style: const TextStyle(fontSize: 10.5)),
      selected: selected,
      onSelected: onSelected,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _sliderRow({
    Key? sliderKey,
    required String label,
    required String valueText,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 120,
          child: Text(
            '$label: $valueText',
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
          ),
        ),
        Expanded(
          child: Slider(
            key: sliderKey,
            value: value.clamp(min, max),
            min: min,
            max: max,
            activeColor: Colors.amberAccent,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  String _acroPresetLabel(AcroRatePreset preset) {
    switch (preset) {
      case AcroRatePreset.smooth:
        return 'Suave';
      case AcroRatePreset.standard:
        return 'Padrão';
      case AcroRatePreset.freestyle:
        return 'Estilo Livre';
      case AcroRatePreset.pureAcro:
        return 'Acro Puro';
    }
  }
}
