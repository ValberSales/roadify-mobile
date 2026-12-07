import 'package:roadify_app/l10n/app_localizations_catalog.dart';
import 'package:flutter/material.dart';
import 'package:roadify_app/core/database/daos/run_dao.dart';
import 'package:roadify_app/core/database/timestamp_extensions.dart';
import 'package:roadify_app/core/di/setup_locator.dart';
import 'package:roadify_app/core/widgets/app_loading_indicator.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../core/utils/snackbar_helper.dart';
import '../services/run_details_loader.dart';
import '../services/run_export_service.dart';
import '../services/sensor_specs_serializer.dart';
import '../viewmodel/dados_viewmodel.dart';
import 'widgets/run_completed_route_map.dart';

enum _SortOption {
  data('sortCreationDate', Icons.calendar_today_outlined),
  quilometragem('sortMileage', Icons.route_outlined),
  alfabetica('sortAlphabetical', Icons.sort_by_alpha_rounded),
  tamanho('sortFileSize', Icons.sd_storage_outlined);

  const _SortOption(this.labelKey, this.icon);
  final String labelKey;
  final IconData icon;

  String localizedLabel(BuildContext context) =>
      AppLocalizations.of(context).text(labelKey);
}

String _normalize(String input) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const to = 'aaaaaeeeeiiiiooooouuuucn';
  var out = input.toLowerCase();
  for (var i = 0; i < from.length; i++) {
    out = out.replaceAll(from[i], to[i]);
  }
  return out;
}

class DadosScreen extends StatefulWidget {
  final DadosViewModel? viewModel;

  const DadosScreen({super.key, this.viewModel});

  @override
  State<DadosScreen> createState() => _DadosScreenState();
}

class _DadosScreenState extends State<DadosScreen> {
  late final DadosViewModel _viewModel;
  late final bool _ownsViewModel;
  _SortOption _sort = _SortOption.data;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _ownsViewModel = widget.viewModel == null;
    _viewModel =
        widget.viewModel ??
            DadosViewModel(getIt<RunDao>(), getIt<RunExportService>());
  }

  @override
  void dispose() {
    if (_ownsViewModel) _viewModel.dispose();
    super.dispose();
  }

  Future<void> _exportRun(RunListItem run) async {
    try {
      final savedPath = await _viewModel.exportRun(run.id);
      if (!mounted || savedPath == null) return; // null = usuário cancelou
      SnackbarHelper.showSuccess(
        context,
        message: AppLocalizations.of(context)
            .text('zipSavedSuccess')
            .replaceAll('{title}', run.title),
      );
    } catch (e) {
      if (!mounted) return;
      SnackbarHelper.showError(
        context,
        message: AppLocalizations.of(context)
            .text('exportRunError')
            .replaceAll('{error}', '$e'),
      );
    }
  }

  Future<void> _exportSensorSpecs(RunListItem run, SensorSpecFormat format) async {
    try {
      final savedPath = await _viewModel.exportSensorSpecs(run.id, format);
      if (!mounted || savedPath == null) return;
      SnackbarHelper.showSuccess(
        context,
        message: AppLocalizations.of(context)
            .text('sensorSpecsSavedToast')
            .replaceAll('{format}', format.extension.toUpperCase())
            .replaceAll('{title}', run.title),
      );
    } catch (e) {
      if (!mounted) return;
      SnackbarHelper.showError(
        context,
        message: AppLocalizations.of(context)
            .text('exportRunError')
            .replaceAll('{error}', '$e'),
      );
    }
  }

  void _openRunDetailsModal(RunListItem run) {
    final gpsFuture = _viewModel.getRunGpsCoordinates(run.id);
    final vehicleFuture = _viewModel.getRunVehicleLabel(run.vehicleId);
    final inspectionFuture = _viewModel.getRunInspectionData(run.id);

    RunDetailsBottomSheet.show(
      context,
      run: run,
      gpsCoordinatesFuture: gpsFuture,
      vehicleLabelFuture: vehicleFuture,
      inspectionFuture: inspectionFuture,
      onExport: () => _exportRun(run),
      onExportSensorSpecs: (format) => _exportSensorSpecs(run, format),
    );
  }

  List<RunListItem> _applyFilterAndSort(List<RunListItem> source) {
    final normalizedQuery = _normalize(_searchQuery.trim());

    final list = source.where((r) {
      if (normalizedQuery.isEmpty) return true;

      final titleNormalized = _normalize(r.title);
      final dateNormalized = _normalize(r.dateLabel);

      return titleNormalized.contains(normalizedQuery) ||
          dateNormalized.contains(normalizedQuery);
    }).toList();

    // Ordenação
    switch (_sort) {
      case _SortOption.data:
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case _SortOption.quilometragem:
        list.sort((a, b) => b.km.compareTo(a.km));
      case _SortOption.alfabetica:
        list.sort(
              (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case _SortOption.tamanho:
        list.sort((a, b) => b.sizeMb.compareTo(a.sizeMb));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(AppLocalizations.of(context).text('recordingsTitle'))),
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: _viewModel,
          builder: (context, _) => _buildBody(context),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;
    final qualityColors = context.roadQualityColors;

    if (_viewModel.isLoading) {
      return const AppLoadingIndicator();
    }
    if (_viewModel.error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.space20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, size: 48, color: colors.error),
              const SizedBox(height: AppDimensions.space12),
              Text(
                AppLocalizations.of(context).text('loadingRecordings'),
                style: typography.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppDimensions.space12),
              OutlinedButton(
                onPressed: _viewModel.retry,
                child: Text(AppLocalizations.of(context).text('retry')),
              ),
            ],
          ),
        ),
      );
    }

    final allRuns = _viewModel.items;
    final visibleRuns = _applyFilterAndSort(allRuns);

    return RefreshIndicator(
      onRefresh: _viewModel.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppDimensions.space20,
          AppDimensions.space12,
          AppDimensions.space20,
          AppDimensions.pillDockHeight +
              AppDimensions.pillDockMarginBottom +
              40,
        ),
        children: [
          Text(
            AppLocalizations.of(context)
                .text('runsSummaryHeader')
                .replaceAll('{count}', '${allRuns.length}')
                .replaceAll('{mb}', formatDecimal(_viewModel.totalMb)),
            style: typography.bodyMedium,
          ),
          const SizedBox(height: AppDimensions.space12),

          // Barra de busca
          SearchBar(
            hintText: AppLocalizations.of(context).text('searchRuns'),
            leading: const Icon(Icons.search_rounded),
            elevation: const WidgetStatePropertyAll(0),
            backgroundColor: WidgetStatePropertyAll(
              colors.surfaceContainerHighest.withValues(alpha: 0.5),
            ),
            onChanged: (value) {
              setState(() => _searchQuery = value);
            },
            trailing: _searchQuery.isNotEmpty
                ? [
              IconButton(
                icon: const Icon(Icons.clear_rounded),
                onPressed: () {
                  setState(() => _searchQuery = '');
                },
              ),
            ]
                : null,
          ),

          const SizedBox(height: AppDimensions.space12),

          Align(
            alignment: Alignment.centerRight,
            child: MenuAnchor(
              menuChildren: [
                for (final option in _SortOption.values)
                  MenuItemButton(
                    leadingIcon: Icon(option.icon),
                    trailingIcon: option == _sort
                        ? Icon(Icons.check_rounded, color: colors.primary)
                        : null,
                    onPressed: () => setState(() => _sort = option),
                    child: Text(option.localizedLabel(context)),
                  ),
              ],
              builder: (context, controller, _) {
                return OutlinedButton.icon(
                  onPressed: () => controller.isOpen
                      ? controller.close()
                      : controller.open(),
                  icon: const Icon(Icons.swap_vert_rounded, size: 18),
                  label: Text(AppLocalizations.of(context).text('sort')),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: AppDimensions.space20),

          // Cards de Ensaios
          if (visibleRuns.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppDimensions.space20,
              ),
              child: Center(
                child: Text(
                  allRuns.isEmpty
                      ? AppLocalizations.of(context).text('noRunsRecordedYet')
                      : AppLocalizations.of(context).text('noRunsFound'),
                  style: typography.bodyMedium,
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            for (var i = 0; i < visibleRuns.length; i++) ...[
              if (i > 0) const SizedBox(height: AppDimensions.space12),
              _RunItemCard(
                run: visibleRuns[i],
                isExporting: _viewModel.isExporting(visibleRuns[i].id),
                exportProgress: _viewModel.exportProgress(visibleRuns[i].id),
                onTap: () => _openRunDetailsModal(visibleRuns[i]),
                onExport: () => _exportRun(visibleRuns[i]),
              ),
            ],

          const SizedBox(height: AppDimensions.space20),

          // Banner Informativo Verde Claro
          Container(
            padding: const EdgeInsets.all(AppDimensions.space16),
            decoration: BoxDecoration(
              color: qualityColors.boa.withValues(alpha: 0.12),
              borderRadius: AppDimensions.borderRadiusCard,
              border: Border.all(
                color: qualityColors.boa.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  color: qualityColors.boa,
                ),
                const SizedBox(width: AppDimensions.space12),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context).text('savedRunsDescription'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RunItemCard extends StatelessWidget {
  final RunListItem run;
  final bool isExporting;
  final double? exportProgress;
  final VoidCallback onTap;
  final VoidCallback onExport;

  const _RunItemCard({
    required this.run,
    required this.isExporting,
    required this.exportProgress,
    required this.onTap,
    required this.onExport,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;

    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppDimensions.borderRadiusCard,
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('run-item-card-${run.id}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.space16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      run.title,
                      style: typography.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(run.dateLabel, style: typography.bodySmall),
              const SizedBox(height: 8),
              Text(
                run.metrics,
                style: typography.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppDimensions.space12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: isExporting ? null : onExport,
                      icon: isExporting
                          ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          value: exportProgress,
                        ),
                      )
                          : const Icon(Icons.download_rounded, size: 16),
                      label: Text(
                        isExporting
                            ? AppLocalizations.of(context)
                                  .text('exportingProgress')
                                  .replaceAll(
                                    '{percent}',
                                    '${((exportProgress ?? 0) * 100).round()}',
                                  )
                            : AppLocalizations.of(context).text('exportZip'),
                      ),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Modal Bottom Sheet de Detalhes do Ensaio (SP2-07).
///
/// Exibe detalhadamente odômetro inicial/final, distância percorrida,
/// coordenadas GPS (inicial e final), data/hora e amostras coletadas.
class RunDetailsBottomSheet extends StatelessWidget {
  final RunListItem run;
  final Future<RunGpsCoordinatesSummary> gpsCoordinatesFuture;
  final Future<String?> vehicleLabelFuture;
  final Future<RunInspectionData>? inspectionFuture;
  final VoidCallback onExport;
  final Future<void> Function(SensorSpecFormat format)? onExportSensorSpecs;

  const RunDetailsBottomSheet({
    super.key,
    required this.run,
    required this.gpsCoordinatesFuture,
    required this.vehicleLabelFuture,
    this.inspectionFuture,
    required this.onExport,
    this.onExportSensorSpecs,
  });

  static Future<void> show(
    BuildContext context, {
    required RunListItem run,
    required Future<RunGpsCoordinatesSummary> gpsCoordinatesFuture,
    required Future<String?> vehicleLabelFuture,
    Future<RunInspectionData>? inspectionFuture,
    required VoidCallback onExport,
    Future<void> Function(SensorSpecFormat format)? onExportSensorSpecs,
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
      builder: (modalContext) {
        return RunDetailsBottomSheet(
          run: run,
          gpsCoordinatesFuture: gpsCoordinatesFuture,
          vehicleLabelFuture: vehicleLabelFuture,
          inspectionFuture: inspectionFuture,
          onExport: () {
            Navigator.of(modalContext).pop();
            onExport();
          },
          onExportSensorSpecs: onExportSensorSpecs,
        );
      },
    );
  }

  String _formatEndedAt(BuildContext context, DateTime? endedAt) =>
      endedAt == null
      ? AppLocalizations.of(context).text('notFinished')
      : formatPreciseLocalDateTime(endedAt, includeMillis: false);

  void _showSensorSpecsPreview(
    BuildContext context,
    SensorSpecsSnapshot snapshot,
    SensorSpecFormat initialFormat,
  ) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => _SensorSpecsPreviewDialog(
        snapshot: snapshot,
        initialFormat: initialFormat,
        onExport: onExportSensorSpecs,
      ),
    );
  }

  Widget _sectionCard(BuildContext context, {required Widget child}) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: AppDimensions.borderRadiusCard,
        border: Border.all(color: colors.outlineVariant),
      ),
      child: child,
    );
  }

  Widget _sectionTitle(BuildContext context, IconData icon, String title) {
    final colors = context.colors;
    final typography = context.typography;
    return Row(
      children: [
        Icon(icon, size: 18, color: colors.primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: typography.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }

  String _formatDuration(int totalSeconds) {
    final hours = (totalSeconds ~/ 3600).toString().padLeft(2, '0');
    final minutes = ((totalSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;

    return ConstrainedBox(
      key: const ValueKey('run-details-bottom-sheet'),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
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
            // Cabeçalho com título + botão de fechamento (X)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        run.title,
                        style: typography.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 14,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              '${run.dateLabel} • ${AppLocalizations.of(context).text('durationLabel')}: ${_formatDuration(run.durationSeconds)}',
                              style: typography.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: const ValueKey('close-run-details-icon-button'),
                  tooltip: AppLocalizations.of(context).text('closeDetailsTooltip'),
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
                  mainAxisSize: MainAxisSize.min,
                  children: [

          // Seção 1: Odômetro Inicial, Odômetro Final e Distância Percorrida
          Container(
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
                    Icon(Icons.speed_rounded, size: 18, color: colors.primary),
                    const SizedBox(width: 8),
                    Text(
                      AppLocalizations.of(context).text('odometerAndDistance'),
                      style: typography.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppDimensions.space12),
                Row(
                  children: [
                    Expanded(
                      child: _DetailMetricTile(
                        label: AppLocalizations.of(context).text('odometerStart'),
                        value: '${formatDecimal(run.initialOdometer)} km',
                      ),
                    ),
                    const SizedBox(width: AppDimensions.space12),
                    Expanded(
                      child: _DetailMetricTile(
                        label: AppLocalizations.of(context).text('odometerEnd'),
                        value: '${formatDecimal(run.finalOdometer)} km',
                      ),
                    ),
                    const SizedBox(width: AppDimensions.space12),
                    Expanded(
                      child: _DetailMetricTile(
                        label: AppLocalizations.of(context).text('distance'),
                        value: '${formatDecimal(run.km)} km',
                        highlight: true,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: AppDimensions.space12),

          // Seção 2: Coordenadas GPS (Inicial e Final)
          FutureBuilder<RunGpsCoordinatesSummary>(
            future: gpsCoordinatesFuture,
            builder: (context, snapshot) {
              final coords = snapshot.data ?? const RunGpsCoordinatesSummary();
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
                        Icon(
                          Icons.location_on_rounded,
                          size: 18,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          AppLocalizations.of(
                            context,
                          ).text('gpsCoordinatesTitle'),
                          style: typography.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppDimensions.space12),
                    _CoordinateRow(
                      label: AppLocalizations.of(context).text('initialPoint'),
                      value: coords.startFormatted,
                    ),
                    const SizedBox(height: 6),
                    _CoordinateRow(
                      label: AppLocalizations.of(context).text('finalPoint'),
                      value: coords.endFormatted,
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: AppDimensions.space12),

          // Seção 3: Amostras Coletadas e Volume de Dados
          Container(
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
                    Icon(
                      Icons.analytics_outlined,
                      size: 18,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      AppLocalizations.of(
                        context,
                      ).text('collectedSamplesTitle'),
                      style: typography.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppDimensions.space12),
                Row(
                  children: [
                    Expanded(
                      child: _DetailMetricTile(
                        label: AppLocalizations.of(context).text('inertialSamples'),
                        value: '${run.accelerometerSampleCount}',
                      ),
                    ),
                    const SizedBox(width: AppDimensions.space12),
                    Expanded(
                      child: _DetailMetricTile(
                        label: AppLocalizations.of(context).text('gpsPoints'),
                        value: '${run.gpsPointCount}',
                      ),
                    ),
                    const SizedBox(width: AppDimensions.space12),
                    Expanded(
                      child: _DetailMetricTile(
                        label: AppLocalizations.of(context).text('mediaVolume'),
                        value: '${formatDecimal(run.sizeMb)} MB',
                      ),
                    ),
                  ],
                ),
                if (inspectionFuture != null)
                  FutureBuilder<RunInspectionData>(
                    future: inspectionFuture,
                    builder: (context, snapshot) {
                      final data = snapshot.data;
                      if (data == null || data.run == null) {
                        return const SizedBox.shrink();
                      }
                      final s = data.summary;
                      return Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Divider(height: 12),
                            _CoordinateRow(
                              label: AppLocalizations.of(context)
                                  .text('gyroscopeSamples'),
                              value: '${s.gyroscopeSampleCount}',
                            ),
                            if (s.firstAccelAt != null) ...[
                              const SizedBox(height: 4),
                              _CoordinateRow(
                                label: 'Acelerômetro',
                                value:
                                    '${formatPreciseLocalDateTime(s.firstAccelAt!)} → ${formatPreciseLocalTime(s.lastAccelAt ?? s.firstAccelAt!)}',
                              ),
                            ],
                            if (s.firstGyroAt != null) ...[
                              const SizedBox(height: 4),
                              _CoordinateRow(
                                label: 'Giroscópio',
                                value:
                                    '${formatPreciseLocalDateTime(s.firstGyroAt!)} → ${formatPreciseLocalTime(s.lastGyroAt ?? s.firstGyroAt!)}',
                              ),
                            ],
                            if (s.firstGpsAt != null) ...[
                              const SizedBox(height: 4),
                              _CoordinateRow(
                                label: 'GPS',
                                value:
                                    '${formatPreciseLocalDateTime(s.firstGpsAt!)} → ${formatPreciseLocalTime(s.lastGpsAt ?? s.firstGpsAt!)}',
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),

          const SizedBox(height: AppDimensions.space12),

          // Mapa Interativo da Rota e Pins de Mídia (Requisito 3)
          if (inspectionFuture != null) ...[
            FutureBuilder<RunInspectionData>(
              future: inspectionFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return _sectionCard(
                    context,
                    child: const SizedBox(
                      height: 120,
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  );
                }
                final inspection = snapshot.data;
                if (inspection == null ||
                    (inspection.gpsPoints.isEmpty &&
                        inspection.mediaItems.isEmpty)) {
                  return const SizedBox.shrink();
                }
                return _sectionCard(
                  context,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionTitle(
                        context,
                        Icons.map_outlined,
                        AppLocalizations.of(context)
                            .text('completedRouteMapTitle'),
                      ),
                      const SizedBox(height: AppDimensions.space12),
                      RunCompletedRouteMap(inspection: inspection),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: AppDimensions.space12),
          ],

          // Seção 4: Mídias (fotos, vídeos e áudios)
          _sectionCard(
            context,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionTitle(
                  context,
                  Icons.perm_media_outlined,
                  AppLocalizations.of(context).text('registeredMediaTitle'),
                ),
                const SizedBox(height: AppDimensions.space12),
                Row(
                  children: [
                    Expanded(
                      child: _DetailMetricTile(
                        key: const ValueKey('run-details-photo-count'),
                        label: AppLocalizations.of(context).text('photos'),
                        value: '${run.photoCount}',
                      ),
                    ),
                    const SizedBox(width: AppDimensions.space8),
                    Expanded(
                      child: _DetailMetricTile(
                        key: const ValueKey('run-details-video-count'),
                        label: AppLocalizations.of(context).text('videos'),
                        value: '${run.videoCount}',
                      ),
                    ),
                    const SizedBox(width: AppDimensions.space8),
                    Expanded(
                      child: _DetailMetricTile(
                        key: const ValueKey('run-details-audio-count'),
                        label: AppLocalizations.of(context).text('audios'),
                        value: '${run.audioCount}',
                      ),
                    ),
                    const SizedBox(width: AppDimensions.space8),
                    Expanded(
                      child: _DetailMetricTile(
                        label: AppLocalizations.of(context).text('total'),
                        value: '${run.mediaCount}',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: AppDimensions.space12),

          // Seção 4B: Especificações dos Sensores e Arquivos (Requisito 4)
          if (inspectionFuture != null) ...[
            FutureBuilder<RunInspectionData>(
              future: inspectionFuture,
              builder: (context, snapshot) {
                final specs = snapshot.data?.sensorSpecs;
                if (specs == null) return const SizedBox.shrink();
                return _sectionCard(
                  context,
                  child: Column(
                    key: const ValueKey('run-details-sensor-specs-section'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionTitle(
                        context,
                        Icons.memory_rounded,
                        AppLocalizations.of(context).text('sensorSpecsTitle'),
                      ),
                      const SizedBox(height: AppDimensions.space8),
                      for (final s in specs.sensors) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${s.sensorName} • ${s.configuredSetting}',
                                style: typography.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${s.vendor} • ${s.hardwareName} (${s.minFrequency}–${s.maxFrequency} ${s.frequencyUnit}, rec: ${s.recommendedFrequency} ${s.frequencyUnit})',
                                style: typography.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const Divider(height: 16),
                      Text(
                        AppLocalizations.of(context)
                            .text('sensorSpecsAvailableFilesHint'),
                        style: typography.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final fmt in SensorSpecFormat.values)
                            ActionChip(
                              key: ValueKey('view-specs-${fmt.extension}'),
                              avatar: const Icon(Icons.visibility_outlined, size: 16),
                              label: Text(
                                '${AppLocalizations.of(context).text('viewSpecsBtn')} ${fmt.extension.toUpperCase()}',
                              ),
                              onPressed: () =>
                                  _showSensorSpecsPreview(context, specs, fmt),
                            ),
                        ],
                      ),
                      if (onExportSensorSpecs != null) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final fmt in SensorSpecFormat.values)
                              OutlinedButton.icon(
                                key: ValueKey('export-specs-${fmt.extension}'),
                                onPressed: () => onExportSensorSpecs!(fmt),
                                icon: const Icon(Icons.file_download_outlined, size: 16),
                                label: Text(
                                  '${AppLocalizations.of(context).text('exportSpecsBtn')} ${fmt.extension.toUpperCase()}',
                                ),
                                style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: AppDimensions.space12),
          ],

          // Seção 5: Status, dispositivo e veículo
          _sectionCard(
            context,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionTitle(
                  context,
                  Icons.info_outline_rounded,
                  AppLocalizations.of(context).text('collectionInfoTitle'),
                ),
                const SizedBox(height: AppDimensions.space12),
                _CoordinateRow(
                  label: AppLocalizations.of(context).text('statusLabel'),
                  value: run.isFinished
                      ? AppLocalizations.of(context).text('statusFinished')
                      : AppLocalizations.of(context).text('statusIncomplete'),
                ),
                const SizedBox(height: 6),
                _CoordinateRow(
                  label: AppLocalizations.of(context).text('endedAtLabel'),
                  value: _formatEndedAt(context, run.endedAt),
                ),
                const SizedBox(height: 6),
                FutureBuilder<String?>(
                  future: vehicleLabelFuture,
                  builder: (context, snapshot) => _CoordinateRow(
                    label: AppLocalizations.of(context).text('vehicleLabel'),
                    value:
                        snapshot.data ??
                        AppLocalizations.of(context).text('notInformed'),
                  ),
                ),
                const SizedBox(height: 6),
                _CoordinateRow(
                  label: AppLocalizations.of(context).text('deviceLabel'),
                  value: run.deviceLabel,
                ),
                const SizedBox(height: 6),
                _CoordinateRow(
                  label: AppLocalizations.of(
                    context,
                  ).text('initialBatteryLabel'),
                  value: run.initialBatteryPercent != null
                      ? '${run.initialBatteryPercent}%'
                      : AppLocalizations.of(context).text('notRecorded'),
                ),
              ],
            ),
          ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: AppDimensions.space16),

            // Botões de ação: Exportar ZIP e Fechar
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('close-run-details-button'),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(AppLocalizations.of(context).text('close')),
                  ),
                ),
                const SizedBox(width: AppDimensions.space12),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: onExport,
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: Text(
                      AppLocalizations.of(context).text('exportZip'),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailMetricTile extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;

  const _DetailMetricTile({
    super.key,
    required this.label,
    required this.value,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: typography.labelSmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: typography.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: highlight ? colors.primary : colors.onSurface,
          ),
        ),
      ],
    );
  }
}

class _CoordinateRow extends StatelessWidget {
  final String label;
  final String value;

  const _CoordinateRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: typography.bodySmall?.copyWith(color: colors.onSurfaceVariant),
        ),
        Flexible(
          child: Text(
            value,
            style: typography.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.onSurface,
            ),
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
  }
}

class _SensorSpecsPreviewDialog extends StatefulWidget {
  final SensorSpecsSnapshot snapshot;
  final SensorSpecFormat initialFormat;
  final Future<void> Function(SensorSpecFormat format)? onExport;

  const _SensorSpecsPreviewDialog({
    required this.snapshot,
    required this.initialFormat,
    this.onExport,
  });

  @override
  State<_SensorSpecsPreviewDialog> createState() =>
      _SensorSpecsPreviewDialogState();
}

class _SensorSpecsPreviewDialogState extends State<_SensorSpecsPreviewDialog> {
  late SensorSpecFormat _format;

  @override
  void initState() {
    super.initState();
    _format = widget.initialFormat;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final formatted = SensorSpecsSerializer.formatAs(widget.snapshot, _format);

    return AlertDialog(
      key: const ValueKey('preview-sensor-specs-dialog'),
      title: Text(l10n.text('sensorSpecsTitle')),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final fmt in SensorSpecFormat.values)
                  ChoiceChip(
                    label: Text(fmt.extension.toUpperCase()),
                    selected: _format == fmt,
                    onSelected: (_) => setState(() => _format = fmt),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.45,
              ),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    formatted,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.onExport != null)
          TextButton.icon(
            onPressed: () => widget.onExport!(_format),
            icon: const Icon(Icons.download_rounded, size: 18),
            label: Text(
              '${l10n.text('exportSpecsBtn')} ${_format.extension.toUpperCase()}',
            ),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.text('close')),
        ),
      ],
    );
  }
}