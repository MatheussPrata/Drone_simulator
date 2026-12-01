import 'package:drone_simulator/models/control_settings.dart';
import 'package:drone_simulator/models/weather_profile.dart';
import 'package:flutter/material.dart';

enum _PendingConfirmation { none, restart, exit }

/// Card modal escuro/translúcido de pausa exibido sobre a tela de voo,
/// com controles rápidos inline e confirmação para reiniciar/sair.
class PauseMenuOverlay extends StatefulWidget {
  final VoidCallback onResume;
  final VoidCallback onOpenSettings;
  final VoidCallback onRestart;
  final VoidCallback onExitToHome;

  /// Abre o painel unificado de ajustes (Controles, Áudio, Acro, Clima, Backup).
  final VoidCallback? onOpenUnifiedSettings;

  final AudioMixerSettings? audioMixer;
  final ValueChanged<AudioMixerSettings>? onAudioMixerChanged;

  final bool? fpvLensEffect;
  final ValueChanged<bool>? onFpvLensChanged;

  final WeatherPreset? weatherPreset;
  final ValueChanged<WeatherPreset>? onWeatherPresetChanged;

  const PauseMenuOverlay({
    super.key,
    required this.onResume,
    required this.onOpenSettings,
    required this.onRestart,
    required this.onExitToHome,
    this.onOpenUnifiedSettings,
    this.audioMixer,
    this.onAudioMixerChanged,
    this.fpvLensEffect,
    this.onFpvLensChanged,
    this.weatherPreset,
    this.onWeatherPresetChanged,
  });

  @override
  State<PauseMenuOverlay> createState() => _PauseMenuOverlayState();
}

class _PauseMenuOverlayState extends State<PauseMenuOverlay> {
  _PendingConfirmation _pending = _PendingConfirmation.none;
  late AudioMixerSettings _audioMixer;
  late bool _fpvLens;
  WeatherPreset? _weather;

  @override
  void initState() {
    super.initState();
    _audioMixer = widget.audioMixer ?? const AudioMixerSettings();
    _fpvLens = widget.fpvLensEffect ?? true;
    _weather = widget.weatherPreset;
  }

  @override
  void didUpdateWidget(covariant PauseMenuOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.audioMixer != null && widget.audioMixer != oldWidget.audioMixer) {
      _audioMixer = widget.audioMixer!;
    }
    if (widget.fpvLensEffect != null &&
        widget.fpvLensEffect != oldWidget.fpvLensEffect) {
      _fpvLens = widget.fpvLensEffect!;
    }
    if (widget.weatherPreset != oldWidget.weatherPreset) {
      _weather = widget.weatherPreset;
    }
  }

  void _updateAudio(AudioMixerSettings next) {
    setState(() => _audioMixer = next);
    widget.onAudioMixerChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final hasQuickControls = widget.onAudioMixerChanged != null ||
        widget.onFpvLensChanged != null ||
        widget.onWeatherPresetChanged != null;

    return Positioned.fill(
      child: Material(
        color: Colors.black.withOpacity(0.74),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460, maxHeight: 340),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xEE101824),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white24),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.pause_circle_filled,
                            color: Color(0xFF00D4FF),
                            size: 20,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'SIMULAÇÃO PAUSADA',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.0,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          _PauseActionButton(
                            key: const Key('btn_pause_resume'),
                            icon: Icons.play_arrow_rounded,
                            label: 'CONTINUAR',
                            color: const Color(0xFF00C853),
                            onPressed: widget.onResume,
                          ),
                          _PauseActionButton(
                            key: const Key('btn_pause_settings'),
                            icon: Icons.tune_rounded,
                            label: 'AJUSTES',
                            color: const Color(0xFF00B0FF),
                            onPressed: widget.onOpenSettings,
                          ),
                          if (widget.onOpenUnifiedSettings != null)
                            _PauseActionButton(
                              key: const Key('btn_pause_unified_settings'),
                              icon: Icons.settings_suggest_rounded,
                              label: 'AJUSTES+',
                              color: const Color(0xFF7C4DFF),
                              onPressed: widget.onOpenUnifiedSettings!,
                            ),
                          _PauseActionButton(
                            key: const Key('btn_pause_restart'),
                            icon: Icons.refresh_rounded,
                            label: 'REINICIAR',
                            color: const Color(0xFFFFB300),
                            onPressed: () {
                              setState(() {
                                _pending = _PendingConfirmation.restart;
                              });
                            },
                          ),
                          _PauseActionButton(
                            key: const Key('btn_pause_exit'),
                            icon: Icons.exit_to_app_rounded,
                            label: 'SAIR',
                            color: const Color(0xFFFF5252),
                            onPressed: () {
                              setState(() {
                                _pending = _PendingConfirmation.exit;
                              });
                            },
                          ),
                        ],
                      ),
                      if (_pending != _PendingConfirmation.none) ...[
                        const SizedBox(height: 10),
                        _buildConfirmationBanner(),
                      ],
                      if (hasQuickControls) ...[
                        const SizedBox(height: 10),
                        const Divider(color: Colors.white12, height: 1),
                        const SizedBox(height: 8),
                        _buildQuickControls(),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildConfirmationBanner() {
    final isRestart = _pending == _PendingConfirmation.restart;
    final message = isRestart
        ? 'Reiniciar a sessão atual?'
        : 'Sair e voltar para o menu inicial?';
    final confirmLabel = isRestart ? 'CONFIRMAR REINÍCIO' : 'CONFIRMAR SAÍDA';
    final confirmKey = isRestart
        ? const Key('btn_confirm_restart')
        : const Key('btn_confirm_exit');

    return Container(
      key: const Key('pause_confirmation_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isRestart
              ? const Color(0xFFFFB300).withOpacity(0.5)
              : const Color(0xFFFF5252).withOpacity(0.5),
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            message,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              TextButton(
                key: const Key('btn_cancel_confirmation'),
                onPressed: () =>
                    setState(() => _pending = _PendingConfirmation.none),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white70,
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('CANCELAR', style: TextStyle(fontSize: 11)),
              ),
              ElevatedButton(
                key: confirmKey,
                onPressed: () {
                  final action = _pending;
                  setState(() => _pending = _PendingConfirmation.none);
                  if (action == _PendingConfirmation.restart) {
                    widget.onRestart();
                  } else if (action == _PendingConfirmation.exit) {
                    widget.onExitToHome();
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: isRestart
                      ? const Color(0xFFFFB300)
                      : const Color(0xFFFF5252),
                  foregroundColor: Colors.black,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: Text(
                  confirmLabel,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickControls() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.onAudioMixerChanged != null) ...[
          _CompactVolumeRow(
            label: 'Motores',
            value: _audioMixer.motorsVolume,
            onChanged: (v) =>
                _updateAudio(_audioMixer.copyWith(motorsVolume: v)),
          ),
          _CompactVolumeRow(
            label: 'Efeitos',
            value: _audioMixer.effectsVolume,
            onChanged: (v) =>
                _updateAudio(_audioMixer.copyWith(effectsVolume: v)),
          ),
          _CompactVolumeRow(
            label: 'Ambiente',
            value: _audioMixer.ambientVolume,
            onChanged: (v) =>
                _updateAudio(_audioMixer.copyWith(ambientVolume: v)),
          ),
        ],
        if (widget.onFpvLensChanged != null)
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Lente FPV',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
              Switch(
                key: const Key('switch_pause_fpv_lens'),
                value: _fpvLens,
                onChanged: (val) {
                  setState(() => _fpvLens = val);
                  widget.onFpvLensChanged?.call(val);
                },
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ],
          ),
        if (widget.onWeatherPresetChanged != null) ...[
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final preset in WeatherPreset.values)
                ChoiceChip(
                  label: Text(
                    preset.labelPt,
                    style: const TextStyle(fontSize: 10),
                  ),
                  selected: _weather == preset,
                  onSelected: (_) {
                    setState(() => _weather = preset);
                    widget.onWeatherPresetChanged?.call(preset);
                  },
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _PauseActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onPressed;

  const _PauseActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      button: true,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 16),
        label: Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: color.withOpacity(0.18),
          foregroundColor: color,
          side: BorderSide(color: color.withOpacity(0.55)),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          visualDensity: VisualDensity.compact,
        ),
      ),
    );
  }
}

class _CompactVolumeRow extends StatelessWidget {
  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  const _CompactVolumeRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 64,
          child: Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 2.5,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
            ),
            child: Slider(
              value: value.clamp(0.0, 1.0),
              onChanged: onChanged,
            ),
          ),
        ),
        SizedBox(
          width: 32,
          child: Text(
            '${(value * 100).round()}%',
            textAlign: TextAlign.right,
            style: const TextStyle(color: Colors.white60, fontSize: 10),
          ),
        ),
      ],
    );
  }
}
