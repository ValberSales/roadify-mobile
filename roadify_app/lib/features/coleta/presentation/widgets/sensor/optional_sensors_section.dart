import 'package:flutter/material.dart';
import 'package:roadify_app/l10n/app_localizations_catalog.dart';
import 'package:flutter/services.dart';
import 'package:roadify_app/core/theme/theme_extensions.dart';
import 'package:roadify_app/features/coleta/presentation/widgets/sensor/sensor_configuration_card.dart';
import 'package:roadify_app/features/coleta/presentation/widgets/sensor/sensor_frequency_selector.dart';
import 'package:roadify_app/features/coleta/presentation/widgets/sensor/sensor_option.dart';
import 'package:roadify_app/features/coleta/presentation/widgets/sensor/sensor_section_heading.dart';
import 'package:roadify_app/features/coleta/viewmodels/coleta_viewmodel.dart';

import '../../../../../core/theme/app_dimensions.dart';

class OptionalSensorsSection extends StatefulWidget {
  final Set<SensorColeta> selectedSensors;
  final SensorSelectionChanged onSensorChanged;
  final OptionalSensorSettings settings;
  final ValueChanged<OptionalSensorSettings> onSettingsChanged;
  final DeviceSensorsCatalog? hardwareCatalog;

  const OptionalSensorsSection({
    super.key,
    required this.selectedSensors,
    required this.onSensorChanged,
    required this.settings,
    required this.onSettingsChanged,
    this.hardwareCatalog,
  });

  @override
  State<OptionalSensorsSection> createState() => _OptionalSensorsSectionState();
}

class _OptionalSensorsSectionState extends State<OptionalSensorsSection> {
  late final TextEditingController _gyroscopeController;
  late final TextEditingController _cameraIntervalController;
  late final TextEditingController _audioIntervalController;
  late final TextEditingController _audioDurationController;
  bool _customGyroscopeFrequency = false;

  static const _gyroscopePresets = [50, 100, 200, 400, 500];
  static const _maximumVideoDurationSeconds = 120;
  static const _maximumAudioDurationSeconds = 300;

  @override
  void initState() {
    super.initState();
    final settings = widget.settings;
    _customGyroscopeFrequency = !_gyroscopePresets.contains(
      settings.gyroscopeFrequencyHz,
    );
    _gyroscopeController = TextEditingController(
      text: _customGyroscopeFrequency
          ? settings.gyroscopeFrequencyHz.toString()
          : '',
    );
    _cameraIntervalController = TextEditingController(
      text: settings.camera.interval.toString(),
    );
    _audioIntervalController = TextEditingController(
      text: settings.audio.interval.toString(),
    );
    _audioDurationController = TextEditingController(
      text: settings.audio.durationSeconds.toString(),
    );
  }

  @override
  void dispose() {
    _gyroscopeController.dispose();
    _cameraIntervalController.dispose();
    _audioIntervalController.dispose();
    _audioDurationController.dispose();
    super.dispose();
  }

  void _updateSettings({
    int? gyroscopeFrequencyHz,
    CameraCaptureSettings? camera,
    AudioCaptureSettings? audio,
  }) {
    final current = widget.settings;
    widget.onSettingsChanged(
      OptionalSensorSettings(
        gyroscopeFrequencyHz:
            gyroscopeFrequencyHz ?? current.gyroscopeFrequencyHz,
        camera: camera ?? current.camera,
        audio: audio ?? current.audio,
      ),
    );
  }

  String? _validateGyroscopeFrequency(String? value) {
    final l10n = AppLocalizations.of(context);
    final rate = int.tryParse(value?.trim() ?? '');
    if (rate == null) return l10n.text('customFrequencyError');
    final gyroSpec = widget.hardwareCatalog?.specFor(SensorColeta.giroscopio);
    final minHz = gyroSpec?.minFrequencyHz ?? 50;
    final maxHz = gyroSpec?.maxFrequencyHz ?? 500;
    if (rate < minHz || rate > maxHz) {
      return l10n
          .text('frequencyRangeDynamic')
          .replaceAll('{min}', '$minHz')
          .replaceAll('{max}', '$maxHz')
          .replaceAll('{unit}', 'Hz');
    }
    return null;
  }

  String? _validateInterval(String? value, CaptureIntervalUnit unit) {
    final l10n = AppLocalizations.of(context);
    final interval = int.tryParse(value?.trim() ?? '');
    if (interval == null) return l10n.text('integerIntervalError');
    final (minimum, maximum) = switch (unit) {
      CaptureIntervalUnit.minutes => (1, 59),
      CaptureIntervalUnit.hours => (1, 24),
      CaptureIntervalUnit.meters => (1, 9999),
      CaptureIntervalUnit.kilometers => (1, 999),
    };
    if (interval < minimum || interval > maximum) {
      return l10n
          .text('valueBetweenRange')
          .replaceAll('{min}', '$minimum')
          .replaceAll('{max}', '$maximum');
    }
    return null;
  }

  String? _validateAudioDuration(String? value) {
    final l10n = AppLocalizations.of(context);
    final duration = int.tryParse(value?.trim() ?? '');
    if (duration == null) return l10n.text('durationIntegerError');
    if (duration < 1 || duration > _maximumAudioDurationSeconds) {
      return l10n
          .text('durationBetweenRange')
          .replaceAll('{max}', '$_maximumAudioDurationSeconds');
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final catalog = widget.hardwareCatalog;
    final gyroSpec = catalog?.specFor(SensorColeta.giroscopio);
    final cameraSpec = catalog?.specFor(SensorColeta.camera);
    final audioSpec = catalog?.specFor(SensorColeta.audio);

    final gyroAvailable = gyroSpec?.isAvailable ?? true;
    final gyroMinHz = gyroSpec?.minFrequencyHz ?? 50;
    final gyroMaxHz = gyroSpec?.maxFrequencyHz ?? 500;
    final cameraAvailable = cameraSpec?.isAvailable ?? true;
    final audioAvailable = audioSpec?.isAvailable ?? true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SensorSectionHeading(
          title: l10n.text('optionalSensors'),
          subtitle: l10n.text('optionalSensorsSubtitle'),
          icon: Icons.tune_rounded,
        ),
        const SizedBox(height: AppDimensions.space12),
        SensorConfigurationCard(
          sensor: SensorColeta.giroscopio,
          title: l10n.text('gyroscope'),
          subtitle: l10n.text('gyroscopeSubtitle'),
          icon: Icons.screen_rotation_alt_rounded,
          available: gyroAvailable,
          selected:
              gyroAvailable &&
              widget.selectedSensors.contains(SensorColeta.giroscopio),
          onChanged: gyroAvailable ? widget.onSensorChanged : null,
          settings: SensorFrequencySelector(
            keyPrefix: 'gyro',
            minimum: gyroMinHz,
            maximum: gyroMaxHz,
            title: l10n.text('gyroscopeFrequencyTitle'),
            unit: 'Hz',
            presets: _gyroscopePresets,
            currentValue: widget.settings.gyroscopeFrequencyHz,
            customController: _gyroscopeController,
            onChanged: (rate) => _updateSettings(gyroscopeFrequencyHz: rate),
            validator: _validateGyroscopeFrequency,
            inputHint: l10n.text('example250'),
            inputHelper: l10n.text('allowedRange'),
            inputIcon: Icons.screen_rotation_alt_rounded,
          ),
        ),
        const SizedBox(height: AppDimensions.space12),
        SensorConfigurationCard(
          sensor: SensorColeta.camera,
          title: l10n.text('camera'),
          subtitle: l10n.text('cameraSubtitle'),
          icon: Icons.photo_camera_outlined,
          available: cameraAvailable,
          selected:
              cameraAvailable &&
              widget.selectedSensors.contains(SensorColeta.camera),
          onChanged: cameraAvailable ? widget.onSensorChanged : null,
          settings: _cameraSettings(),
        ),
        const SizedBox(height: AppDimensions.space12),
        SensorConfigurationCard(
          sensor: SensorColeta.audio,
          title: l10n.text('audio'),
          subtitle: l10n.text('audioSubtitle'),
          icon: Icons.mic_none_rounded,
          available: audioAvailable,
          selected:
              audioAvailable &&
              widget.selectedSensors.contains(SensorColeta.audio),
          onChanged: audioAvailable ? widget.onSensorChanged : null,
          settings: _audioSettings(),
        ),
      ],
    );
  }

  Widget _cameraSettings() {
    final camera = widget.settings.camera;
    final l10n = AppLocalizations.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.text('content'), style: context.typography.labelLarge),
        const SizedBox(height: AppDimensions.space8),
        Wrap(
          spacing: AppDimensions.space8,
          children: CameraMediaType.values.map((type) {
            final (label, icon) = switch (type) {
              CameraMediaType.photos => (l10n.text('photos'), Icons.photo_outlined),
              CameraMediaType.videos => (l10n.text('videos'), Icons.videocam_outlined),
              CameraMediaType.photosAndVideos => (
                l10n.text('photosAndVideos'),
                Icons.perm_media_outlined,
              ),
            };
            final selected = camera.mediaType == type;
            return ChoiceChip(
              key: ValueKey('camera-media-${type.name}'),
              avatar: Icon(icon, size: 18),
              label: Text(label),
              selected: selected,
              selectedColor: context.colors.primary,
              labelStyle: TextStyle(
                color: selected
                    ? context.colors.onPrimary
                    : context.colors.onSurface,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
              onSelected: (_) => _updateSettings(
                camera: CameraCaptureSettings(
                  mediaType: type,
                  facing: camera.facing,
                  automatic: camera.automatic,
                  interval: camera.interval,
                  intervalUnit: camera.intervalUnit,
                  videoDurationSeconds: camera.videoDurationSeconds,
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: AppDimensions.space12),
        Text(AppLocalizations.of(context).text('cameraUsed'), style: context.typography.labelLarge),
        const SizedBox(height: AppDimensions.space8),
        Wrap(
          spacing: AppDimensions.space8,
          children: CameraFacing.values.map((facing) {
            final cameraSpec = widget.hardwareCatalog?.specFor(
              SensorColeta.camera,
            );
            final facingAvailable = facing == CameraFacing.front
                ? (cameraSpec?.hasFrontCamera ?? true)
                : (cameraSpec?.hasRearCamera ?? true);
            final selected = facingAvailable && camera.facing == facing;
            final isFront = facing == CameraFacing.front;
            return ChoiceChip(
              key: ValueKey('camera-facing-${facing.name}'),
              avatar: Icon(
                isFront
                    ? Icons.camera_front_outlined
                    : Icons.camera_rear_outlined,
                size: 18,
              ),
              label: Text(isFront ? AppLocalizations.of(context).text('front') : AppLocalizations.of(context).text('rear')),
              selected: selected,
              selectedColor: context.colors.primary,
              labelStyle: TextStyle(
                color: selected
                    ? context.colors.onPrimary
                    : context.colors.onSurface,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
              onSelected: facingAvailable
                  ? (_) => _updateSettings(
                      camera: CameraCaptureSettings(
                        mediaType: camera.mediaType,
                        facing: facing,
                        automatic: camera.automatic,
                        interval: camera.interval,
                        intervalUnit: camera.intervalUnit,
                        videoDurationSeconds: camera.videoDurationSeconds,
                      ),
                    )
                  : null,
            );
          }).toList(),
        ),
        if (camera.mediaType != CameraMediaType.photos) ...[
          const SizedBox(height: AppDimensions.space12),
          TextFormField(
            key: const ValueKey('video-duration-seconds'),
            initialValue: camera.videoDurationSeconds.toString(),
            autovalidateMode: AutovalidateMode.always,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: l10n.text('videoMaxDuration'),
              suffixText: l10n.text('secondsUnit'),
              prefixIcon: const Icon(Icons.timer_outlined),
              helperText: l10n.text('videoDurationRange'),
            ),
            validator: (value) {
              final duration = int.tryParse(value?.trim() ?? '');
              if (duration == null || duration < 1) {
                return l10n.text('videoDurationValidationError');
              }
              if (duration > _maximumVideoDurationSeconds) {
                return l10n
                    .text('videoMaxSafeDurationError')
                    .replaceAll('{max}', '$_maximumVideoDurationSeconds');
              }
              return null;
            },
            onChanged: (value) {
              final duration = int.tryParse(value);
              if (duration != null &&
                  duration > 0 &&
                  duration <= _maximumVideoDurationSeconds) {
                _updateSettings(
                  camera: CameraCaptureSettings(
                    mediaType: camera.mediaType,
                    facing: camera.facing,
                    automatic: camera.automatic,
                    interval: camera.interval,
                    intervalUnit: camera.intervalUnit,
                    videoDurationSeconds: duration,
                  ),
                );
              }
            },
          ),
        ],
        const SizedBox(height: AppDimensions.space8),
        _AutoCaptureSwitch(
          controlKey: const ValueKey('camera-auto-capture'),
          title: AppLocalizations.of(context).text('automaticCapture'),
          subtitle: AppLocalizations.of(context).text('optionalByTimeDistance'),
          value: camera.automatic,
          onChanged: (automatic) => _updateSettings(
            camera: CameraCaptureSettings(
              mediaType: camera.mediaType,
              facing: camera.facing,
              automatic: automatic,
              interval: camera.interval,
              intervalUnit: camera.intervalUnit,
              videoDurationSeconds: camera.videoDurationSeconds,
            ),
          ),
        ),
        if (camera.automatic)
          _CaptureIntervalEditor(
            key: const ValueKey('camera-capture-interval'),
            controller: _cameraIntervalController,
            unit: camera.intervalUnit,
            onUnitChanged: (unit) {
              _updateSettings(
                camera: CameraCaptureSettings(
                  mediaType: camera.mediaType,
                  facing: camera.facing,
                  automatic: camera.automatic,
                  interval: camera.interval,
                  intervalUnit: unit,
                  videoDurationSeconds: camera.videoDurationSeconds,
                ),
              );
            },
            onValueChanged: (value) => _updateSettings(
              camera: CameraCaptureSettings(
                mediaType: camera.mediaType,
                facing: camera.facing,
                automatic: camera.automatic,
                interval: int.tryParse(value) ?? camera.interval,
                intervalUnit: camera.intervalUnit,
                videoDurationSeconds: camera.videoDurationSeconds,
              ),
            ),
            validator: (value) => _validateInterval(value, camera.intervalUnit),
            keyPrefix: 'camera',
          ),
      ],
    );
  }

  Widget _audioSettings() {
    final audio = widget.settings.audio;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AutoCaptureSwitch(
          controlKey: const ValueKey('audio-auto-capture'),
          title: AppLocalizations.of(context).text('automaticRecording'),
          subtitle: AppLocalizations.of(context).text('optionalByTimeDistance'),
          value: audio.automatic,
          onChanged: (automatic) => _updateSettings(
            audio: AudioCaptureSettings(
              automatic: automatic,
              interval: audio.interval,
              intervalUnit: audio.intervalUnit,
              durationSeconds: audio.durationSeconds,
            ),
          ),
        ),
        if (audio.automatic) ...[
          _CaptureIntervalEditor(
            key: const ValueKey('audio-capture-interval'),
            controller: _audioIntervalController,
            unit: audio.intervalUnit,
            onUnitChanged: (unit) {
              _updateSettings(
                audio: AudioCaptureSettings(
                  automatic: audio.automatic,
                  interval: audio.interval,
                  intervalUnit: unit,
                  durationSeconds: audio.durationSeconds,
                ),
              );
            },
            onValueChanged: (value) => _updateSettings(
              audio: AudioCaptureSettings(
                automatic: audio.automatic,
                interval: int.tryParse(value) ?? audio.interval,
                intervalUnit: audio.intervalUnit,
                durationSeconds: audio.durationSeconds,
              ),
            ),
            validator: (value) => _validateInterval(value, audio.intervalUnit),
            keyPrefix: 'audio',
          ),
          const SizedBox(height: AppDimensions.space12),
          TextFormField(
            key: const ValueKey('audio-capture-duration'),
            controller: _audioDurationController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).text('recordingDuration'),
              suffixText: AppLocalizations.of(context).text('secondsUnit'),
              prefixIcon: const Icon(Icons.timer_outlined),
              helperText:
                  AppLocalizations.of(context).text('audioDurationRange'),
            ),
            validator: _validateAudioDuration,
            onChanged: (value) {
              final duration = int.tryParse(value);
              if (duration != null &&
                  duration > 0 &&
                  duration <= _maximumAudioDurationSeconds) {
                _updateSettings(
                  audio: AudioCaptureSettings(
                    automatic: audio.automatic,
                    interval: audio.interval,
                    intervalUnit: audio.intervalUnit,
                    durationSeconds: duration,
                  ),
                );
              }
            },
          ),
        ],
      ],
    );
  }
}

class _AutoCaptureSwitch extends StatelessWidget {
  final Key controlKey;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _AutoCaptureSwitch({
    required this.controlKey,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.typography.titleSmall),
                Text(
                  subtitle,
                  style: context.typography.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(key: controlKey, value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _CaptureIntervalEditor extends StatelessWidget {
  final TextEditingController controller;
  final CaptureIntervalUnit unit;
  final ValueChanged<CaptureIntervalUnit> onUnitChanged;
  final ValueChanged<String> onValueChanged;
  final String? Function(String?) validator;
  final String keyPrefix;

  const _CaptureIntervalEditor({
    super.key,
    required this.controller,
    required this.unit,
    required this.onUnitChanged,
    required this.onValueChanged,
    required this.validator,
    required this.keyPrefix,
  });

  String _unitLabel(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return switch (unit) {
      CaptureIntervalUnit.minutes => l10n.text('minutesLower'),
      CaptureIntervalUnit.hours => l10n.text('hoursLower'),
      CaptureIntervalUnit.meters => l10n.text('metersLower'),
      CaptureIntervalUnit.kilometers => l10n.text('kilometersLower'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextFormField(
            key: ValueKey('$keyPrefix-capture-interval-value'),
            controller: controller,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration: InputDecoration(
              labelText: l10n.text('everyIntervalLabel'),
              suffixText: _unitLabel(context),
            ),
            validator: validator,
            onChanged: onValueChanged,
          ),
        ),
        const SizedBox(width: AppDimensions.space8),
        Expanded(
          child: DropdownButtonFormField<CaptureIntervalUnit>(
            key: ValueKey('$keyPrefix-capture-interval-unit'),
            initialValue: unit,
            decoration: InputDecoration(labelText: l10n.text('unitLabel')),
            items: [
              DropdownMenuItem(
                value: CaptureIntervalUnit.minutes,
                child: Text(l10n.text('minutes')),
              ),
              DropdownMenuItem(
                value: CaptureIntervalUnit.hours,
                child: Text(l10n.text('hours')),
              ),
              DropdownMenuItem(
                value: CaptureIntervalUnit.meters,
                child: Text(l10n.text('meters')),
              ),
              DropdownMenuItem(
                value: CaptureIntervalUnit.kilometers,
                child: Text(l10n.text('kilometers')),
              ),
            ],
            onChanged: (value) {
              if (value != null) onUnitChanged(value);
            },
          ),
        ),
      ],
    );
  }
}
