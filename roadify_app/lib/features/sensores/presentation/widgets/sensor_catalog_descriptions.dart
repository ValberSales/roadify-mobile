import 'package:flutter/material.dart';
import 'package:roadify_app/core/device/device_hardware_service.dart';
import 'package:roadify_app/l10n/app_localizations_catalog.dart';

class SensorCatalogInfo {
  final String title;
  final String shortSubtitle;
  final String purpose;
  final String functionDescription;
  final String usageGuide;
  final String recommendedRationale;
  final IconData icon;
  final Color accentColor;
  final List<String> permissions;
  final String outputFormat;

  const SensorCatalogInfo({
    required this.title,
    required this.shortSubtitle,
    required this.purpose,
    required this.functionDescription,
    required this.usageGuide,
    required this.recommendedRationale,
    required this.icon,
    required this.accentColor,
    required this.permissions,
    required this.outputFormat,
  });

  static SensorCatalogInfo resolve(
    BuildContext context,
    DeviceSensorSpec spec,
  ) {
    final l10n = AppLocalizations.of(context);
    return switch (spec.sensor) {
      SensorColeta.acelerometro => SensorCatalogInfo(
        title: l10n.text('accelerometer'),
        shortSubtitle: l10n.text('roadIrregularity'),
        purpose: l10n.text('accelPurpose'),
        functionDescription: l10n.text('accelFunction'),
        usageGuide: l10n.text('accelUsage'),
        recommendedRationale: l10n
            .text('accelRecommendedRationale')
            .replaceAll('{hz}', '${spec.recommendedFrequencyHz}'),
        icon: Icons.speed_rounded,
        accentColor: const Color(0xFF3B82F6),
        permissions: [l10n.text('accelPermissions')],
        outputFormat: 'acc.txt (;) / sensor_readings.csv',
      ),
      SensorColeta.gps => SensorCatalogInfo(
        title: l10n.text('gps'),
        shortSubtitle: l10n.text('gpsRoads'),
        purpose: l10n.text('gpsPurpose'),
        functionDescription: l10n.text('gpsFunction'),
        usageGuide: l10n.text('gpsUsage'),
        recommendedRationale: l10n
            .text('gpsRecommendedRationale')
            .replaceAll('{hz}', '${spec.recommendedFrequencyHz}'),
        icon: Icons.satellite_alt_rounded,
        accentColor: const Color(0xFF0EA5E9),
        permissions: [l10n.text('gpsPermissions')],
        outputFormat: 'gps.txt (;) / gps_points.csv',
      ),
      SensorColeta.giroscopio => SensorCatalogInfo(
        title: l10n.text('gyroscope'),
        shortSubtitle: l10n.text('gyroscopeSubtitle'),
        purpose: l10n.text('gyroPurpose'),
        functionDescription: l10n.text('gyroFunction'),
        usageGuide: l10n.text('gyroUsage'),
        recommendedRationale: l10n
            .text('gyroRecommendedRationale')
            .replaceAll('{hz}', '${spec.recommendedFrequencyHz}'),
        icon: Icons.screen_rotation_alt_rounded,
        accentColor: const Color(0xFF8B5CF6),
        permissions: [l10n.text('gyroPermissions')],
        outputFormat: 'gyro.txt (;) / gyroscope.csv / sensor_readings.csv',
      ),
      SensorColeta.camera => SensorCatalogInfo(
        title: l10n.text('camera'),
        shortSubtitle: l10n.text('cameraSubtitle'),
        purpose: l10n.text('cameraPurpose'),
        functionDescription: l10n.text('cameraFunction'),
        usageGuide: l10n.text('cameraUsage'),
        recommendedRationale: l10n
            .text('cameraRecommendedRationale')
            .replaceAll('{hz}', '${spec.recommendedFrequencyHz}'),
        icon: Icons.photo_camera_outlined,
        accentColor: const Color(0xFF10B981),
        permissions: [l10n.text('cameraPermissions')],
        outputFormat: l10n.text('cameraOutputFormat'),
      ),
      SensorColeta.audio => SensorCatalogInfo(
        title: l10n.text('audio'),
        shortSubtitle: l10n.text('audioSubtitle'),
        purpose: l10n.text('audioPurpose'),
        functionDescription: l10n.text('audioFunction'),
        usageGuide: l10n.text('audioUsage'),
        recommendedRationale: l10n
            .text('audioRecommendedRationale')
            .replaceAll(
              '{khz}',
              (spec.recommendedFrequencyHz / 1000).toStringAsFixed(1),
            ),
        icon: Icons.mic_none_rounded,
        accentColor: const Color(0xFFF59E0B),
        permissions: [l10n.text('audioPermissions')],
        outputFormat: l10n.text('audioOutputFormat'),
      ),
    };
  }
}
