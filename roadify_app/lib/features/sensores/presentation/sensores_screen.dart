import 'package:roadify_app/l10n/app_localizations_catalog.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:roadify_app/core/device/device_hardware_service.dart';
import 'package:roadify_app/core/di/setup_locator.dart';
import 'package:roadify_app/core/widgets/app_loading_indicator.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/theme_extensions.dart';
import '../models/nivel_bolha_state.dart';
import '../viewmodel/nivel_bolha_viewmodel.dart';
import 'widgets/bubble_mode_selector.dart';
import 'widgets/circular_bubble_level.dart';
import 'widgets/live_waveform_chart.dart';
import 'widgets/sensor_catalog_descriptions.dart';
import 'widgets/sensor_detail_modal_sheet.dart';
import 'widgets/t_bubble_level.dart';

/// Tela de Sensores & Nível Bolha.
///
/// Aba 1: Nível Bolha (Circular 2D e Tubular em T, calibração persistida).
/// Aba 2: Catálogo organizado de todos os sensores do dispositivo utilizados
/// pelo app, com resumo ao vivo e modal expansível com especificações e sinal.
class SensoresScreen extends StatefulWidget {
  final NivelBolhaViewModel? viewModel;
  final DeviceHardwareService? hardwareService;

  const SensoresScreen({
    super.key,
    this.viewModel,
    this.hardwareService,
  });

  @override
  State<SensoresScreen> createState() => _SensoresScreenState();
}

class _SensoresScreenState extends State<SensoresScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late final NivelBolhaViewModel _viewModel;
  late final bool _ownsViewModel;
  late final DeviceHardwareService _hardwareService;
  DeviceSensorsCatalog _catalog = DeviceSensorsCatalog.fallback();
  bool _isLoadingCalibration = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    final isWidgetTest = WidgetsBinding.instance.runtimeType
        .toString()
        .contains('Test');
    _ownsViewModel = widget.viewModel == null;
    _viewModel =
        widget.viewModel ?? NivelBolhaViewModel(autoStart: !isWidgetTest);
    _hardwareService = widget.hardwareService ??
        (getIt.isRegistered<DeviceHardwareService>()
            ? getIt<DeviceHardwareService>()
            : DeviceHardwareService());
    unawaited(_loadInitialData());
  }

  Future<void> _loadInitialData() async {
    await _viewModel.loadPersistedCalibration();
    final catalog = await _hardwareService.getSensorsCatalog();
    if (!mounted) return;
    setState(() {
      _catalog = catalog;
      _isLoadingCalibration = false;
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    if (_ownsViewModel) {
      _viewModel.dispose();
    }
    super.dispose();
  }

  String _formatSigned(double value, {int decimals = 2}) {
    final sign = value >= 0 ? '+' : '';
    return '$sign${value.toStringAsFixed(decimals).replaceAll('.', ',')}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;

    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).text('sensorScreenTitle')),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: colors.primary,
          labelColor: colors.primary,
          tabs: [
            Tab(text: AppLocalizations.of(context).text('bubbleLevel'), icon: Icon(Icons.screen_rotation_rounded)),
            Tab(text: AppLocalizations.of(context).text('sensorsCatalogTab'), icon: Icon(Icons.sensors_rounded)),
          ],
        ),
      ),
      body: ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) {
          final state = _viewModel.state;
          final isDark = context.isDarkMode;

          if (_isLoadingCalibration) {
            return const AppLoadingIndicator();
          }

          return TabBarView(
            controller: _tabController,
            children: [
              // Aba 1: Nível Bolha com arquitetura MVVM e Tara Persistida
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppDimensions.space20,
                  AppDimensions.space16,
                  AppDimensions.space20,
                  AppDimensions.pillDockHeight +
                      AppDimensions.pillDockMarginBottom +
                      40,
                ),
                child: Column(
                  children: [
                    // Texto orientativo de alinhamento veicular
                    Text(
                      AppLocalizations.of(context).text('levelingInstruction'),
                      style: typography.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppDimensions.space16),

                    // Seletor de Modo (Auto / Circular 2D / Tubular T)
                    BubbleModeSelector(
                      currentMode: state.selectedMode,
                      onModeChanged: _viewModel.setMode,
                    ),
                    const SizedBox(height: AppDimensions.space12),

                    // Banner de status da orientação e modo ativo
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color:
                            (isDark
                                    ? colors.surfaceContainerHighest
                                    : Colors.grey.shade100)
                                .withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: colors.outlineVariant.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  state.detectedOrientation ==
                                          DeviceOrientationMode.horizontal
                                      ? Icons.table_restaurant_rounded
                                      : Icons.stay_current_portrait_rounded,
                                  size: 16,
                                  color: colors.primary,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    AppLocalizations.of(context)
                                        .text('posturePrefix')
                                        .replaceAll(
                                          '{posture}',
                                          state.detectedOrientation
                                              .localizedLabel(context),
                                        ),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: colors.onSurface,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colors.primary.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                AppLocalizations.of(context)
                                    .text('view')
                                    .replaceAll(
                                      '{mode}',
                                      state.activeMode.localizedLabel(context),
                                    ),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: colors.primary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimensions.space20),

                    // Exibição Dinâmica do Nível com transição suave
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      transitionBuilder: (child, animation) {
                        return FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale: Tween<double>(
                              begin: 0.95,
                              end: 1.0,
                            ).animate(animation),
                            child: child,
                          ),
                        );
                      },
                      child: state.activeMode == BubbleDisplayMode.circular2D
                          ? CircularBubbleLevel(
                              key: const ValueKey('circular_level'),
                              state: state,
                            )
                          : TBubbleLevel(
                              key: const ValueKey('t_level'),
                              state: state,
                            ),
                    ),
                    const SizedBox(height: AppDimensions.space20),

                    // Cards com Leituras dos Eixos X e Y
                    Row(
                      children: [
                        Expanded(
                          child: _AxisAngleCard(
                            label: AppLocalizations.of(context).text('axisXRoll'),
                            subtitle: AppLocalizations.of(context).text('sideTilt'),
                            angle: state.calibratedAngleX,
                            isLevel: state.isLevelX,
                          ),
                        ),
                        const SizedBox(width: AppDimensions.space12),
                        Expanded(
                          child: _AxisAngleCard(
                            label: AppLocalizations.of(context).text('axisYPitch'),
                            subtitle: AppLocalizations.of(context).text('frontTilt'),
                            angle: state.calibratedAngleY,
                            isLevel: state.isLevelY,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppDimensions.space12),

                    // Card de Status do Nivelamento Geral
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: state.isLevel
                            ? AppColors.success.withValues(alpha: 0.1)
                            : colors.surface,
                        borderRadius: AppDimensions.borderRadiusCard,
                        border: Border.all(
                          color: state.isLevel
                              ? AppColors.success
                              : colors.outlineVariant,
                          width: state.isLevel ? 1.5 : 1.0,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            state.isLevel
                                ? Icons.verified_rounded
                                : Icons.info_outline_rounded,
                            color: state.isLevel
                                ? AppColors.success
                                : colors.onSurfaceVariant,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  state.isLevel
                                      ? AppLocalizations.of(context)
                                            .text('perfectlyLeveled')
                                      : AppLocalizations.of(context)
                                            .text('misaligned'),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: state.isLevel
                                        ? AppColors.success
                                        : colors.onSurface,
                                  ),
                                ),
                              Text(
                                state.isLevel
                                    ? AppLocalizations.of(context)
                                          .text('toleranceReachedMsg')
                                    : AppLocalizations.of(context)
                                          .text('adjustMountOrCalibrateMsg'),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppDimensions.space20),

                  // Botão Principal: Calibrar Nível (Zerar Nível)
                  SizedBox(
                    width: double.infinity,
                    height: AppDimensions.buttonHeight,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: colors.onPrimary,
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppDimensions.borderRadiusMedium,
                        ),
                      ),
                      onPressed: () {
                        unawaited(HapticFeedback.mediumImpact());
                        _viewModel.calibrate();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              AppLocalizations.of(context)
                                  .text('levelCalibratedToast'),
                            ),
                            behavior: SnackBarBehavior.floating,
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                      child: Text(
                        state.isCalibrated
                            ? AppLocalizations.of(context)
                                  .text('recalibrateLevelZero')
                            : AppLocalizations.of(context)
                                  .text('calibrateLevelZero'),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (state.isCalibrated) ...[
                    const SizedBox(height: AppDimensions.space8),
                    TextButton.icon(
                      onPressed: () {
                        unawaited(HapticFeedback.lightImpact());
                        _viewModel.resetCalibration();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              AppLocalizations.of(context)
                                  .text('tareRemovedToast'),
                            ),
                            behavior: SnackBarBehavior.floating,
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                      icon: const Icon(Icons.restart_alt_rounded, size: 18),
                      label: Text(
                        AppLocalizations.of(context)
                            .text('removeTareBtn')
                            .replaceAll(
                              '{offsetX}',
                              _formatSigned(state.calibOffsetX, decimals: 1),
                            )
                            .replaceAll(
                              '{offsetY}',
                              _formatSigned(state.calibOffsetY, decimals: 1),
                            ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Aba 2: Sensores — Catálogo completo de sensores do app com especificações e modal expansível
            _SensorsCatalogTab(
              catalog: _catalog,
              viewModel: _viewModel,
              state: state,
              formatSigned: _formatSigned,
              onRefreshCatalog: () async {
                final refreshed = await _hardwareService.getSensorsCatalog(
                  forceRefresh: true,
                );
                if (!mounted) return;
                setState(() => _catalog = refreshed);
              },
            ),
          ],
        );
      },
    ),
  );
}
}

class _SensorsCatalogTab extends StatelessWidget {
  final DeviceSensorsCatalog catalog;
  final NivelBolhaViewModel viewModel;
  final NivelBolhaState state;
  final String Function(double, {int decimals}) formatSigned;
  final Future<void> Function() onRefreshCatalog;

  const _SensorsCatalogTab({
    required this.catalog,
    required this.viewModel,
    required this.state,
    required this.formatSigned,
    required this.onRefreshCatalog,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final l10n = AppLocalizations.of(context);
    final specs = catalog.allSpecs;
    final availableCount = catalog.availableCount;

    return RefreshIndicator(
      onRefresh: onRefreshCatalog,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.space20,
          AppDimensions.space16,
          AppDimensions.space20,
          AppDimensions.pillDockHeight +
              AppDimensions.pillDockMarginBottom +
              40,
        ),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colors.primary.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.memory_rounded, size: 20, color: colors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n
                        .text('sensorsAvailableSummary')
                        .replaceAll('{available}', '$availableCount')
                        .replaceAll('{total}', '${specs.length}'),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppDimensions.space16),
          for (var i = 0; i < specs.length; i++) ...[
            if (i > 0) const SizedBox(height: AppDimensions.space12),
            _SensorCatalogCard(
              spec: specs[i],
              viewModel: viewModel,
              state: state,
              formatSigned: formatSigned,
              onExpand: () => SensorDetailModalSheet.show(
                context,
                spec: specs[i],
                viewModel: viewModel,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SensorCatalogCard extends StatelessWidget {
  final DeviceSensorSpec spec;
  final NivelBolhaViewModel viewModel;
  final NivelBolhaState state;
  final String Function(double, {int decimals}) formatSigned;
  final VoidCallback onExpand;

  const _SensorCatalogCard({
    required this.spec,
    required this.viewModel,
    required this.state,
    required this.formatSigned,
    required this.onExpand,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;
    final l10n = AppLocalizations.of(context);
    final info = SensorCatalogInfo.resolve(context, spec);

    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppDimensions.borderRadiusCard,
        side: BorderSide(
          color: spec.isAvailable
              ? colors.outlineVariant
              : colors.error.withValues(alpha: 0.35),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('sensor-catalog-card-${spec.sensor.name}'),
        onTap: onExpand,
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.space16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: (spec.isAvailable ? info.accentColor : colors.outline)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      info.icon,
                      color: spec.isAvailable ? info.accentColor : colors.outline,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          info.title,
                          style: typography.titleMedium?.copyWith(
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
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: ValueKey('expand-sensor-${spec.sensor.name}'),
                    tooltip: l10n.text('sensorExpandDetails'),
                    onPressed: onExpand,
                    icon: const Icon(Icons.open_in_full_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _CatalogBadge(
                    label: spec.isAvailable
                        ? l10n.text('sensorAvailableBadge')
                        : l10n.text('sensorUnavailableBadge'),
                    color: spec.isAvailable
                        ? const Color(0xFF10B981)
                        : colors.error,
                  ),
                  _CatalogBadge(
                    label: spec.isRequired
                        ? l10n.text('requiredBadge')
                        : l10n.text('optionalSensors'),
                    color: spec.isRequired ? colors.primary : colors.secondary,
                  ),
                  _CatalogBadge(
                    label:
                        '${spec.minFrequencyHz}–${spec.maxFrequencyHz} ${spec.frequencyUnit}',
                    color: info.accentColor,
                  ),
                  _CatalogBadge(
                    label: l10n
                        .text('sensorRecShort')
                        .replaceAll('{value}', '${spec.recommendedFrequencyHz}')
                        .replaceAll('{unit}', spec.frequencyUnit),
                    color: info.accentColor,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                info.purpose,
                style: typography.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${l10n.text('sensorAllowedLimitsLabel')}: ${spec.limitsLabel}',
                      style: typography.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _buildLiveSnippet(context, info),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Flexible(
                    child: Text(
                      l10n.text('sensorExpandDetails'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: colors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 14,
                    color: colors.primary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLiveSnippet(BuildContext context, SensorCatalogInfo info) {
    final l10n = AppLocalizations.of(context);
    if (!spec.isAvailable) {
      return Text(
        l10n.text('sensorUnavailableOnDevice'),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: context.colors.error,
        ),
      );
    }

    return switch (spec.sensor) {
      SensorColeta.acelerometro => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LiveWaveformChart(
              key: const ValueKey('live-chart-accelerometer'),
              sampleTick: viewModel.sampleTick,
              minValue: -14.0,
              maxValue: 14.0,
              unitLabel: 'm/s²',
              height: 82,
              series: [
                WaveformSeries(
                  label: 'X',
                  color: const Color(0xFFEF4444),
                  values: viewModel.signalHistory
                      .map((s) => s.accelX)
                      .toList(growable: false),
                ),
                WaveformSeries(
                  label: 'Y',
                  color: const Color(0xFF10B981),
                  values: viewModel.signalHistory
                      .map((s) => s.accelY)
                      .toList(growable: false),
                ),
                WaveformSeries(
                  label: 'Z',
                  color: const Color(0xFF3B82F6),
                  values: viewModel.signalHistory
                      .map((s) => s.accelZ)
                      .toList(growable: false),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                AxisPillBadge(
                  label: 'X',
                  value: formatSigned(state.accelX),
                  unit: 'm/s²',
                  color: const Color(0xFFEF4444),
                ),
                AxisPillBadge(
                  label: 'Y',
                  value: formatSigned(state.accelY),
                  unit: 'm/s²',
                  color: const Color(0xFF10B981),
                ),
                AxisPillBadge(
                  label: 'Z',
                  value: formatSigned(state.accelZ),
                  unit: 'm/s²',
                  color: const Color(0xFF3B82F6),
                ),
              ],
            ),
          ],
        ),
      SensorColeta.giroscopio => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LiveWaveformChart(
              key: const ValueKey('live-chart-gyroscope'),
              sampleTick: viewModel.sampleTick,
              minValue: -3.0,
              maxValue: 3.0,
              unitLabel: 'rad/s',
              height: 82,
              series: [
                WaveformSeries(
                  label: 'X',
                  color: const Color(0xFFF59E0B),
                  values: viewModel.signalHistory
                      .map((s) => s.gyroX)
                      .toList(growable: false),
                ),
                WaveformSeries(
                  label: 'Y',
                  color: const Color(0xFF8B5CF6),
                  values: viewModel.signalHistory
                      .map((s) => s.gyroY)
                      .toList(growable: false),
                ),
                WaveformSeries(
                  label: 'Z',
                  color: const Color(0xFF06B6D4),
                  values: viewModel.signalHistory
                      .map((s) => s.gyroZ)
                      .toList(growable: false),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                AxisPillBadge(
                  label: 'X',
                  value: formatSigned(state.gyroX),
                  unit: 'rad/s',
                  color: const Color(0xFFF59E0B),
                ),
                AxisPillBadge(
                  label: 'Y',
                  value: formatSigned(state.gyroY),
                  unit: 'rad/s',
                  color: const Color(0xFF8B5CF6),
                ),
                AxisPillBadge(
                  label: 'Z',
                  value: formatSigned(state.gyroZ),
                  unit: 'rad/s',
                  color: const Color(0xFF06B6D4),
                ),
              ],
            ),
          ],
        ),
      SensorColeta.gps => Row(
          key: const ValueKey('live-card-gps'),
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                '${state.gpsLatitude.toStringAsFixed(5)}°, ${state.gpsLongitude.toStringAsFixed(5)}°',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'monospace',
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${state.gpsSpeed.toStringAsFixed(1)} km/h • ±${state.gpsAccuracy.toStringAsFixed(1)}m',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: info.accentColor,
              ),
            ),
          ],
        ),
      SensorColeta.camera => Text(
          l10n
              .text('sensorCameraCardSnippet')
              .replaceAll('{rear}', spec.hasRearCamera ? 'OK' : '--')
              .replaceAll('{front}', spec.hasFrontCamera ? 'OK' : '--')
              .replaceAll('{fps}', '${spec.maxFrequencyHz}'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      SensorColeta.audio => Text(
          l10n
              .text('sensorAudioCardSnippet')
              .replaceAll(
                '{khz}',
                (spec.recommendedFrequencyHz / 1000).toStringAsFixed(1),
              ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
    };
  }
}

class _CatalogBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _CatalogBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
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

/// Card de exibição angular por eixo no Nível Bolha.
class _AxisAngleCard extends StatelessWidget {
  final String label;
  final String subtitle;
  final double angle;
  final bool isLevel;

  const _AxisAngleCard({
    required this.label,
    required this.subtitle,
    required this.angle,
    required this.isLevel,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;

    return Container(
      padding: const EdgeInsets.all(AppDimensions.space12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppDimensions.borderRadiusCard,
        border: Border.all(
          color: isLevel ? AppColors.success : colors.outlineVariant,
          width: isLevel ? 1.5 : 1.0,
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: typography.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isLevel
                        ? AppColors.success
                        : colors.onSurfaceVariant,
                  ),
                ),
              ),
              if (isLevel) ...[
                const SizedBox(width: 4),
                const Icon(
                  Icons.check_circle_rounded,
                  size: 14,
                  color: AppColors.success,
                ),
              ],
            ],
          ),
          const SizedBox(height: 2),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: angle),
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            builder: (context, animAngle, _) {
              return Text(
                '${animAngle >= 0 ? '+' : ''}${animAngle.toStringAsFixed(1)}°',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: isLevel ? AppColors.success : colors.onSurface,
                ),
              );
            },
          ),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 10,
              color: colors.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}
