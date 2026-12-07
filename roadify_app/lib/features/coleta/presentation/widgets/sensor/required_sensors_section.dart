import 'package:flutter/material.dart';
import 'package:roadify_app/l10n/app_localizations_catalog.dart';
import 'package:roadify_app/core/theme/theme_extensions.dart';
import 'package:roadify_app/features/coleta/presentation/widgets/sensor/sensor_configuration_card.dart';
import 'package:roadify_app/features/coleta/presentation/widgets/sensor/sensor_frequency_selector.dart';
import 'package:roadify_app/features/coleta/presentation/widgets/sensor/sensor_section_heading.dart';
import 'package:roadify_app/features/coleta/viewmodels/coleta_viewmodel.dart';

import '../../../../../core/theme/app_dimensions.dart';

class RequiredSensorsSection extends StatelessWidget {
  static const List<int> acelerometroPresets = [100, 200, 300, 400, 500];
  static const List<int> gpsPresets = [1, 2, 5, 10];

  final int accelerometerRate;
  final int accelerometerMinHz;
  final int accelerometerMaxHz;
  final bool accelerometerAvailable;
  final int gpsMinHz;
  final int gpsMaxHz;
  final bool gpsAvailable;
  final ValueChanged<int> onAccelerometerRateChanged;
  final ValueChanged<int> onGpsRateChanged;
  final TextEditingController accelerometerFrequencyController;
  final TextEditingController gpsFrequencyController;
  final String? selectionError;
  final String? Function(String?) validateAccelerometerRate;
  final String? Function(String?) validateGpsRate;

  const RequiredSensorsSection({
    super.key,
    required this.accelerometerRate,
    this.accelerometerMinHz = 50,
    this.accelerometerMaxHz = 500,
    this.accelerometerAvailable = true,
    this.gpsMinHz = 1,
    this.gpsMaxHz = 10,
    this.gpsAvailable = true,
    required this.onAccelerometerRateChanged,
    required this.onGpsRateChanged,
    required this.accelerometerFrequencyController,
    required this.gpsFrequencyController,
    required this.selectionError,
    required this.validateAccelerometerRate,
    required this.validateGpsRate,
  });

  @override
  Widget build(BuildContext context) {
    final typography = context.typography;
    final colors = context.colors;
    final l10n = AppLocalizations.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SensorSectionHeading(
          title: l10n.text('requiredSensors'),
          subtitle: l10n.text('requiredSensorsSubtitle'),
          icon: Icons.priority_high_rounded,
        ),
        const SizedBox(height: AppDimensions.space12),
        SensorConfigurationCard(
          sensor: SensorColeta.acelerometro,
          title: l10n.text('accelerometer'),
          subtitle: l10n.text('roadIrregularity'),
          icon: Icons.speed_rounded,
          selected: accelerometerAvailable,
          requiredSensor: true,
          available: accelerometerAvailable,
          settings: SensorFrequencySelector(
            keyPrefix: 'acc',
            minimum: accelerometerMinHz,
            maximum: accelerometerMaxHz,
            title: l10n.text('accelerometerFrequencyTitle'),
            unit: 'Hz',
            presets: acelerometroPresets,
            currentValue: accelerometerRate,
            customController: accelerometerFrequencyController,
            onChanged: onAccelerometerRateChanged,
            validator: validateAccelerometerRate,
            inputHint: l10n.text('example250'),
            inputHelper: l10n.text('sensorSafetyLimit'),
            inputIcon: Icons.speed_rounded,
          ),
        ),
        const SizedBox(height: AppDimensions.space12),
        SensorConfigurationCard(
          sensor: SensorColeta.gps,
          title: l10n.text('gps'),
          subtitle: l10n.text('gpsRoads'),
          icon: Icons.satellite_alt_rounded,
          selected: gpsAvailable,
          requiredSensor: true,
          available: gpsAvailable,
          settings: SensorFrequencySelector(
            keyPrefix: 'gps',
            minimum: gpsMinHz,
            maximum: gpsMaxHz,
            title: l10n.text('gpsFrequencyTitle'),
            unit: 'Hz',
            presets: gpsPresets,
            currentValue: int.tryParse(gpsFrequencyController.text.trim()),
            customController: gpsFrequencyController,
            onChanged: onGpsRateChanged,
            validator: validateGpsRate,
            inputHint: l10n.text('example8'),
            inputHelper: l10n.text('gnssRange'),
            inputIcon: Icons.satellite_outlined,
          ),
        ),
        if (selectionError != null) ...[
          const SizedBox(height: AppDimensions.space8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppDimensions.space12),
            decoration: BoxDecoration(
              color: colors.errorContainer,
              borderRadius: AppDimensions.borderRadiusMedium,
            ),
            child: Text(
              selectionError!,
              style: typography.bodySmall?.copyWith(
                color: colors.onErrorContainer,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
