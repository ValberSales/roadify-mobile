import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:record/record.dart';
import 'package:roadify_app/core/device/device_hardware_service.dart';
import 'package:roadify_app/core/maps/osm_tile_layer.dart';
import 'package:roadify_app/core/theme/app_dimensions.dart';
import 'package:roadify_app/core/theme/theme_extensions.dart';
import 'package:roadify_app/features/sensores/models/nivel_bolha_state.dart';
import 'package:roadify_app/features/sensores/presentation/widgets/live_waveform_chart.dart';
import 'package:roadify_app/features/sensores/presentation/widgets/sensor_catalog_descriptions.dart';
import 'package:roadify_app/features/sensores/viewmodel/nivel_bolha_viewmodel.dart';
import 'package:roadify_app/l10n/app_localizations_catalog.dart';

/// Modal detalhado de um sensor, exibindo hardware/marca, descrição completa,
/// limites, frequências mínima/máxima/recomendada e sinal ao vivo nas configurações padrão.
class SensorDetailModalSheet extends StatefulWidget {
  final DeviceSensorSpec spec;
  final NivelBolhaViewModel viewModel;

  const SensorDetailModalSheet({
    super.key,
    required this.spec,
    required this.viewModel,
  });

  static Future<void> show(
    BuildContext context, {
    required DeviceSensorSpec spec,
    required NivelBolhaViewModel viewModel,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SensorDetailModalSheet(spec: spec, viewModel: viewModel),
    );
  }

  @override
  State<SensorDetailModalSheet> createState() => _SensorDetailModalSheetState();
}

class _SensorDetailModalSheetState extends State<SensorDetailModalSheet> {
  CameraController? _cameraController;
  bool _cameraInitializing = false;
  String? _cameraStatusMessage;

  AudioRecorder? _audioRecorder;
  StreamSubscription<Amplitude>? _amplitudeSubscription;
  bool _micActive = false;
  double _micDb = -60.0;
  String? _micStatusMessage;

  @override
  void dispose() {
    final cam = _cameraController;
    _cameraController = null;
    if (cam != null) {
      unawaited(cam.dispose());
    }
    unawaited(_stopMicPreview());
    super.dispose();
  }

  Future<void> _toggleCameraPreview() async {
    if (_cameraController != null) {
      final cam = _cameraController!;
      setState(() {
        _cameraController = null;
        _cameraStatusMessage = null;
      });
      await cam.dispose();
      return;
    }

    setState(() {
      _cameraInitializing = true;
      _cameraStatusMessage = null;
    });
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (!mounted) return;
        final l10n = AppLocalizations.of(context);
        setState(() {
          _cameraInitializing = false;
          _cameraStatusMessage = l10n.text('noCameraForPreview');
        });
        return;
      }
      final preferred = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        preferred,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _cameraController = controller;
        _cameraInitializing = false;
      });
    } catch (e) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      setState(() {
        _cameraInitializing = false;
        _cameraStatusMessage =
            l10n.text('cameraModeUnavailable').replaceAll('{error}', '$e');
      });
    }
  }

  Future<void> _toggleMicPreview() async {
    if (_micActive) {
      await _stopMicPreview();
      if (mounted) setState(() => _micActive = false);
      return;
    }
    final l10n = AppLocalizations.of(context);
    try {
      final recorder = AudioRecorder();
      if (!await recorder.hasPermission()) {
        if (!mounted) return;
        setState(() {
          _micStatusMessage = l10n.text('micPermissionRequired');
        });
        await recorder.dispose();
        return;
      }
      _audioRecorder = recorder;
      _amplitudeSubscription = recorder
          .onAmplitudeChanged(const Duration(milliseconds: 150))
          .listen(
            (amp) {
              if (!mounted) return;
              setState(() => _micDb = amp.current);
            },
            onError: (Object err) {
              if (!mounted) return;
              setState(
                () => _micStatusMessage = l10n
                    .text('micModeUnavailable')
                    .replaceAll('{error}', '$err'),
              );
            },
          );
      if (mounted) {
        setState(() {
          _micActive = true;
          _micStatusMessage = null;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _micActive = false;
        _micStatusMessage =
            l10n.text('micModeUnavailable').replaceAll('{error}', '$e');
      });
    }
  }

  Future<void> _stopMicPreview() async {
    await _amplitudeSubscription?.cancel();
    _amplitudeSubscription = null;
    final rec = _audioRecorder;
    _audioRecorder = null;
    if (rec != null) {
      try {
        await rec.dispose();
      } catch (_) {}
    }
  }

  String _formatSigned(double value, {int decimals = 2}) {
    final sign = value >= 0 ? '+' : '';
    return '$sign${value.toStringAsFixed(decimals).replaceAll('.', ',')}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;
    final l10n = AppLocalizations.of(context);
    final spec = widget.spec;
    final info = SensorCatalogInfo.resolve(context, spec);

    return ConstrainedBox(
      key: ValueKey('sensor-detail-modal-${spec.sensor.name}'),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.space20,
          AppDimensions.space4,
          AppDimensions.space20,
          AppDimensions.space24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Cabeçalho: Nome do sensor, Modelo/Marca, Status
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: info.accentColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(info.icon, color: info.accentColor, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        info.title,
                        style: typography.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        spec.modelAndVendor,
                        style: typography.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _StatusChip(
                            label: spec.isAvailable
                                ? l10n.text('sensorAvailableBadge')
                                : l10n.text('sensorUnavailableBadge'),
                            color: spec.isAvailable
                                ? const Color(0xFF10B981)
                                : colors.error,
                          ),
                          _StatusChip(
                            label: spec.isRequired
                                ? l10n.text('requiredBadge')
                                : l10n.text('optionalSensors'),
                            color: spec.isRequired
                                ? colors.primary
                                : colors.secondary,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: const ValueKey('close-sensor-detail-modal'),
                  tooltip: l10n.text('close'),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),

            const SizedBox(height: AppDimensions.space12),

            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Descrição (Para que serve, o que faz, como utilizar)
                    _ModalSectionCard(
                      title: l10n.text('description'),
                      icon: Icons.description_outlined,
                      accent: info.accentColor,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _DetailParagraph(
                            label: l10n.text('sensorPurposeTitle'),
                            text: info.purpose,
                          ),
                          const SizedBox(height: 10),
                          _DetailParagraph(
                            label: l10n.text('sensorFunctionTitle'),
                            text: info.functionDescription,
                          ),
                          const SizedBox(height: 10),
                          _DetailParagraph(
                            label: l10n.text('sensorUsageTitle'),
                            text: info.usageGuide,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimensions.space12),

                    // 2. Limites e Frequências (min, max, recomendada)
                    _ModalSectionCard(
                      title: l10n.text('sensorLimitsTitle'),
                      icon: Icons.tune_rounded,
                      accent: info.accentColor,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _KeyValueRow(
                            label: l10n.text('sensorAllowedLimitsLabel'),
                            value: spec.limitsLabel,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _FrequencyTile(
                                  label: l10n.text('sensorMinFreqLabel'),
                                  value:
                                      '${spec.minFrequencyHz} ${spec.frequencyUnit}',
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _FrequencyTile(
                                  label: l10n.text('sensorRecommendedFreqLabel'),
                                  value:
                                      '${spec.recommendedFrequencyHz} ${spec.frequencyUnit}',
                                  highlighted: true,
                                  accent: info.accentColor,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _FrequencyTile(
                                  label: l10n.text('sensorMaxFreqLabel'),
                                  value:
                                      '${spec.maxFrequencyHz} ${spec.frequencyUnit}',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: info.accentColor.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: info.accentColor.withValues(alpha: 0.25),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 16,
                                  color: info.accentColor,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    info.recommendedRationale,
                                    style: typography.bodySmall?.copyWith(
                                      color: colors.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimensions.space12),

                    // 3. Outras informações pertinentes
                    _ModalSectionCard(
                      title: l10n.text('sensorOtherInfoTitle'),
                      icon: Icons.info_outline_rounded,
                      accent: info.accentColor,
                      child: Column(
                        children: [
                          _KeyValueRow(
                            label: l10n.text('sensorModelVendorLabel'),
                            value: spec.modelAndVendor,
                          ),
                          const SizedBox(height: 6),
                          _KeyValueRow(
                            label: l10n.text('sensorDriverVersionLabel'),
                            value: 'v${spec.version}',
                          ),
                          const SizedBox(height: 6),
                          _KeyValueRow(
                            label: l10n.text('sensorFileOutputLabel'),
                            value: info.outputFormat,
                          ),
                          const SizedBox(height: 6),
                          _KeyValueRow(
                            label: l10n.text('sensorPermissionsLabel'),
                            value: info.permissions.join(', '),
                          ),
                          for (final entry in spec.extraDetails.entries) ...[
                            const SizedBox(height: 6),
                            _KeyValueRow(
                              label: entry.key,
                              value: entry.value,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimensions.space12),

                    // 4. Sinal ao vivo nas configurações padrão
                    _ModalSectionCard(
                      title: l10n.text('sensorLiveSignalDefaultTitle'),
                      icon: Icons.sensors_rounded,
                      accent: info.accentColor,
                      child: _buildLiveSignalSection(context, spec, info),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: AppDimensions.space12),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.text('close')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveSignalSection(
    BuildContext context,
    DeviceSensorSpec spec,
    SensorCatalogInfo info,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;

    if (!spec.isAvailable) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.errorContainer.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: colors.error),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.text('sensorUnsupportedLiveSignal'),
                style: TextStyle(color: colors.onErrorContainer),
              ),
            ),
          ],
        ),
      );
    }

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final state = widget.viewModel.state;
        return switch (spec.sensor) {
          SensorColeta.acelerometro => _buildAccelerometerLive(
            context,
            state,
          ),
          SensorColeta.giroscopio => _buildGyroscopeLive(context, state),
          SensorColeta.gps => _buildGpsLive(context, state),
          SensorColeta.camera => _buildCameraLive(context, spec),
          SensorColeta.audio => _buildAudioLive(context, spec),
        };
      },
    );
  }

  Widget _buildAccelerometerLive(
    BuildContext context,
    NivelBolhaState state,
  ) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LiveWaveformChart(
          key: const ValueKey('modal-live-chart-accelerometer'),
          sampleTick: widget.viewModel.sampleTick,
          minValue: -14.0,
          maxValue: 14.0,
          unitLabel: 'm/s²',
          series: [
            WaveformSeries(
              label: l10n.text('axisXLateral'),
              color: const Color(0xFFEF4444),
              values: widget.viewModel.signalHistory
                  .map((s) => s.accelX)
                  .toList(growable: false),
            ),
            WaveformSeries(
              label: l10n.text('axisYLongitudinal'),
              color: const Color(0xFF10B981),
              values: widget.viewModel.signalHistory
                  .map((s) => s.accelY)
                  .toList(growable: false),
            ),
            WaveformSeries(
              label: l10n.text('axisZVertical'),
              color: const Color(0xFF3B82F6),
              values: widget.viewModel.signalHistory
                  .map((s) => s.accelZ)
                  .toList(growable: false),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            AxisPillBadge(
              label: l10n.text('axisX'),
              value: _formatSigned(state.accelX),
              unit: 'm/s²',
              color: const Color(0xFFEF4444),
            ),
            AxisPillBadge(
              label: l10n.text('axisY'),
              value: _formatSigned(state.accelY),
              unit: 'm/s²',
              color: const Color(0xFF10B981),
            ),
            AxisPillBadge(
              label: l10n.text('axisZ'),
              value: _formatSigned(state.accelZ),
              unit: 'm/s²',
              color: const Color(0xFF3B82F6),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildGyroscopeLive(
    BuildContext context,
    NivelBolhaState state,
  ) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LiveWaveformChart(
          key: const ValueKey('modal-live-chart-gyroscope'),
          sampleTick: widget.viewModel.sampleTick,
          minValue: -3.0,
          maxValue: 3.0,
          unitLabel: 'rad/s',
          series: [
            WaveformSeries(
              label: 'Roll Rate (X)',
              color: const Color(0xFFF59E0B),
              values: widget.viewModel.signalHistory
                  .map((s) => s.gyroX)
                  .toList(growable: false),
            ),
            WaveformSeries(
              label: 'Pitch Rate (Y)',
              color: const Color(0xFF8B5CF6),
              values: widget.viewModel.signalHistory
                  .map((s) => s.gyroY)
                  .toList(growable: false),
            ),
            WaveformSeries(
              label: 'Yaw Rate (Z)',
              color: const Color(0xFF06B6D4),
              values: widget.viewModel.signalHistory
                  .map((s) => s.gyroZ)
                  .toList(growable: false),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            AxisPillBadge(
              label: l10n.text('gyroX'),
              value: _formatSigned(state.gyroX),
              unit: 'rad/s',
              color: const Color(0xFFF59E0B),
            ),
            AxisPillBadge(
              label: l10n.text('gyroY'),
              value: _formatSigned(state.gyroY),
              unit: 'rad/s',
              color: const Color(0xFF8B5CF6),
            ),
            AxisPillBadge(
              label: l10n.text('gyroZ'),
              value: _formatSigned(state.gyroZ),
              unit: 'rad/s',
              color: const Color(0xFF06B6D4),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildGpsLive(BuildContext context, NivelBolhaState state) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final point = LatLng(state.gpsLatitude, state.gpsLongitude);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const ValueKey('modal-live-gps-map'),
          height: 160,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: FlutterMap(
            options: MapOptions(
              initialCenter: point,
              initialZoom: state.hasGpsSignal ? 16 : 4,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.none,
              ),
            ),
            children: [
              buildOsmTileLayer(),
              MarkerLayer(
                markers: [
                  Marker(
                    point: point,
                    width: 32,
                    height: 32,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF0EA5E9),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                      ),
                      child: const Icon(
                        Icons.my_location_rounded,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              buildOsmAttribution(),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _KeyValueRow(
          label: l10n.text('speedLabel'),
          value: '${state.gpsSpeed.toStringAsFixed(1)} km/h',
        ),
        const SizedBox(height: 4),
        _KeyValueRow(
          label: l10n.text('altitudeLabel'),
          value:
              '${state.gpsAltitude.toStringAsFixed(0)} m (±${state.gpsAccuracy.toStringAsFixed(1)} m)',
        ),
        const SizedBox(height: 4),
        _KeyValueRow(
          label: l10n.text('coordinatesLabel'),
          value:
              '${state.gpsLatitude.toStringAsFixed(5)}°, ${state.gpsLongitude.toStringAsFixed(5)}°',
        ),
      ],
    );
  }

  Widget _buildCameraLive(BuildContext context, DeviceSensorSpec spec) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_cameraController?.value.isInitialized == true)
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: _cameraController!.value.aspectRatio,
              child: CameraPreview(_cameraController!),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n
                      .text('sensorRearFrontCameraStatus')
                      .replaceAll(
                        '{rear}',
                        spec.hasRearCamera
                            ? 'OK'
                            : l10n.text('sensorUnavailableBadge'),
                      )
                      .replaceAll(
                        '{front}',
                        spec.hasFrontCamera
                            ? 'OK'
                            : l10n.text('sensorUnavailableBadge'),
                      ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (_cameraStatusMessage != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    _cameraStatusMessage!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('modal-toggle-camera-preview'),
          onPressed: _cameraInitializing ? null : _toggleCameraPreview,
          icon: Icon(
            _cameraController != null
                ? Icons.videocam_off_outlined
                : Icons.photo_camera_outlined,
          ),
          label: Text(
            _cameraInitializing
                ? l10n.text('cameraPreparing')
                : _cameraController != null
                ? l10n.text('stopCameraLive')
                : l10n.text('testCameraLive'),
          ),
        ),
      ],
    );
  }

  Widget _buildAudioLive(BuildContext context, DeviceSensorSpec spec) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final normalized = ((_micDb + 60.0) / 60.0).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _micActive
                        ? l10n.text('micActiveLabel')
                        : l10n.text('micIdleLabel'),
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  Text(
                    '${_micDb.toStringAsFixed(1)} dBFS',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: _micActive ? normalized : 0.05,
                  minHeight: 8,
                  color: const Color(0xFFF59E0B),
                ),
              ),
              if (_micStatusMessage != null) ...[
                const SizedBox(height: 6),
                Text(
                  _micStatusMessage!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.error,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('modal-toggle-mic-preview'),
          onPressed: _toggleMicPreview,
          icon: Icon(_micActive ? Icons.mic_off_rounded : Icons.mic_rounded),
          label: Text(
            _micActive ? l10n.text('stopMicLive') : l10n.text('testMicLive'),
          ),
        ),
      ],
    );
  }
}

class _ModalSectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accent;
  final Widget child;

  const _ModalSectionCard({
    required this.title,
    required this.icon,
    required this.accent,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: AppDimensions.borderRadiusCard,
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: context.typography.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _DetailParagraph extends StatelessWidget {
  final String label;
  final String text;

  const _DetailParagraph({required this.label, required this.text});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: context.typography.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: colors.primary,
          ),
        ),
        const SizedBox(height: 2),
        Text(text, style: context.typography.bodySmall),
      ],
    );
  }
}

class _FrequencyTile extends StatelessWidget {
  final String label;
  final String value;
  final bool highlighted;
  final Color? accent;

  const _FrequencyTile({
    required this.label,
    required this.value,
    this.highlighted = false,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tileColor = accent ?? colors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: highlighted
            ? tileColor.withValues(alpha: 0.12)
            : colors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlighted ? tileColor : colors.outlineVariant,
        ),
      ),
      child: Column(
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: highlighted ? tileColor : colors.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _KeyValueRow extends StatelessWidget {
  final String label;
  final String value;

  const _KeyValueRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            style: context.typography.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          flex: 2,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: context.typography.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
