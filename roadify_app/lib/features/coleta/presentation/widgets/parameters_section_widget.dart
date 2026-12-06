import 'package:flutter/material.dart';
import 'package:roadify_app/l10n/app_localizations_catalog.dart';
import 'package:roadify_app/features/coleta/presentation/widgets/acquisition_parameters_section.dart';
import 'package:roadify_app/features/coleta/presentation/widgets/section_divider.dart';
import 'package:roadify_app/features/coleta/presentation/widgets/sensor/optional_sensors_section.dart';
import 'package:roadify_app/features/coleta/presentation/widgets/sensor/required_sensors_section.dart';
import 'package:roadify_app/features/coleta/presentation/widgets/sensor/sensor_option.dart';
import 'package:roadify_app/features/coleta/viewmodels/coleta_viewmodel.dart';

import '../../../../core/theme/app_dimensions.dart';

class ParametersSectionWidget extends StatefulWidget {
  final Set<SensorColeta> sensoresSelecionados;
  final SensorSelectionChanged onSensorChanged;
  final int taxaAquisicaoHz;
  final ValueChanged<int> onTaxaAquisicaoChanged;
  final TextEditingController frequenciaGpsController;
  final TextEditingController intervaloMetrosController;
  final String? erroSelecaoSensores;
  final OptionalSensorSettings optionalSensorSettings;
  final ValueChanged<OptionalSensorSettings> onOptionalSettingsChanged;
  final VoidCallback? onConfigurationChanged;
  final DeviceSensorsCatalog? hardwareCatalog;

  const ParametersSectionWidget({
    super.key,
    required this.sensoresSelecionados,
    required this.onSensorChanged,
    required this.taxaAquisicaoHz,
    required this.onTaxaAquisicaoChanged,
    required this.frequenciaGpsController,
    required this.intervaloMetrosController,
    required this.optionalSensorSettings,
    required this.onOptionalSettingsChanged,
    this.onConfigurationChanged,
    this.erroSelecaoSensores,
    this.hardwareCatalog,
  });

  @override
  State<ParametersSectionWidget> createState() =>
      _ParametersSectionWidgetState();
}

class _ParametersSectionWidgetState extends State<ParametersSectionWidget> {
  late final TextEditingController _accelerometerFrequencyController;

  int get _accelMinHz =>
      widget.hardwareCatalog?.specFor(SensorColeta.acelerometro).minFrequencyHz ??
      50;
  int get _accelMaxHz =>
      widget.hardwareCatalog?.specFor(SensorColeta.acelerometro).maxFrequencyHz ??
      500;
  int get _gpsMinHz =>
      widget.hardwareCatalog?.specFor(SensorColeta.gps).minFrequencyHz ?? 1;
  int get _gpsMaxHz =>
      widget.hardwareCatalog?.specFor(SensorColeta.gps).maxFrequencyHz ?? 10;

  @override
  void initState() {
    super.initState();
    _accelerometerFrequencyController = TextEditingController(
      text:
          RequiredSensorsSection.acelerometroPresets.contains(
            widget.taxaAquisicaoHz,
          )
          ? ''
          : widget.taxaAquisicaoHz.toString(),
    );
  }

  @override
  void dispose() {
    _accelerometerFrequencyController.dispose();
    super.dispose();
  }

  String? _validateAccelerometerRate(String? value) {
    final l10n = AppLocalizations.of(context);
    if (value == null || value.trim().isEmpty) {
      return l10n.text('enterFrequencyError');
    }
    final rate = int.tryParse(value.trim());
    if (rate == null) return l10n.text('customFrequencyError');
    if (rate < _accelMinHz || rate > _accelMaxHz) {
      return l10n
          .text('frequencyRangeDynamic')
          .replaceAll('{min}', '$_accelMinHz')
          .replaceAll('{max}', '$_accelMaxHz')
          .replaceAll('{unit}', 'Hz');
    }
    return null;
  }

  String? _validateGpsRate(String? value) {
    final l10n = AppLocalizations.of(context);
    if (value == null || value.trim().isEmpty) {
      return l10n.text('enterFrequencyError');
    }
    final rate = int.tryParse(value.trim());
    if (rate == null) return l10n.text('customFrequencyError');
    if (rate < _gpsMinHz || rate > _gpsMaxHz) {
      return l10n
          .text('frequencyRangeDynamic')
          .replaceAll('{min}', '$_gpsMinHz')
          .replaceAll('{max}', '$_gpsMaxHz')
          .replaceAll('{unit}', 'Hz');
    }
    return null;
  }

  String? _validateInterval(String? value) {
    final l10n = AppLocalizations.of(context);
    if (value == null || value.trim().isEmpty) {
      return l10n.text('requiredField');
    }
    final interval = double.tryParse(value.trim().replaceAll(',', '.'));
    if (interval == null || !interval.isFinite || interval <= 0) {
      return l10n.text('positiveDistanceError');
    }
    return null;
  }

  void _updateGpsRate(int rate) {
    setState(() {
      widget.frequenciaGpsController.text = rate.toString();
    });
    widget.onConfigurationChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final accelSpec = widget.hardwareCatalog?.specFor(SensorColeta.acelerometro);
    final gpsSpec = widget.hardwareCatalog?.specFor(SensorColeta.gps);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RequiredSensorsSection(
          accelerometerRate: widget.taxaAquisicaoHz,
          accelerometerMinHz: _accelMinHz,
          accelerometerMaxHz: _accelMaxHz,
          accelerometerAvailable: accelSpec?.isAvailable ?? true,
          gpsMinHz: _gpsMinHz,
          gpsMaxHz: _gpsMaxHz,
          gpsAvailable: gpsSpec?.isAvailable ?? true,
          onAccelerometerRateChanged: (rate) {
            widget.onTaxaAquisicaoChanged(rate);
            widget.onConfigurationChanged?.call();
          },
          onGpsRateChanged: _updateGpsRate,
          accelerometerFrequencyController: _accelerometerFrequencyController,
          gpsFrequencyController: widget.frequenciaGpsController,
          selectionError: widget.erroSelecaoSensores,
          validateAccelerometerRate: _validateAccelerometerRate,
          validateGpsRate: _validateGpsRate,
        ),
        const SizedBox(height: AppDimensions.space20),
        const SectionDivider(icon: Icons.add_rounded),
        const SizedBox(height: AppDimensions.space20),
        OptionalSensorsSection(
          selectedSensors: widget.sensoresSelecionados,
          onSensorChanged: widget.onSensorChanged,
          settings: widget.optionalSensorSettings,
          hardwareCatalog: widget.hardwareCatalog,
          onSettingsChanged: (settings) {
            widget.onOptionalSettingsChanged(settings);
            widget.onConfigurationChanged?.call();
          },
        ),
        const SizedBox(height: AppDimensions.space20),
        const SectionDivider(icon: Icons.straighten_rounded),
        const SizedBox(height: AppDimensions.space20),
        AcquisitionParametersSection(
          intervalController: widget.intervaloMetrosController,
          validator: _validateInterval,
        ),
      ],
    );
  }
}
