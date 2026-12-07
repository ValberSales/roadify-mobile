import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:roadify_app/core/database/app_database.dart';
import 'package:roadify_app/core/database/daos/run_dao.dart';
import 'package:roadify_app/features/dados/services/run_details_loader.dart';
import 'package:roadify_app/features/dados/services/sensor_specs_serializer.dart';
import '../services/run_export_service.dart';

/// Resumo das coordenadas GPS inicial e final de um ensaio (SP2-07).
@immutable
class RunGpsCoordinatesSummary {
  final double? startLatitude;
  final double? startLongitude;
  final double? endLatitude;
  final double? endLongitude;

  const RunGpsCoordinatesSummary({
    this.startLatitude,
    this.startLongitude,
    this.endLatitude,
    this.endLongitude,
  });

  bool get hasCoordinates => startLatitude != null && startLongitude != null;

  String get startFormatted =>
      startLatitude != null && startLongitude != null
          ? '${startLatitude!.toStringAsFixed(5)}, ${startLongitude!.toStringAsFixed(5)}'
          : 'Não registrado';

  String get endFormatted =>
      endLatitude != null && endLongitude != null
          ? '${endLatitude!.toStringAsFixed(5)}, ${endLongitude!.toStringAsFixed(5)}'
          : 'Não registrado';
}

/// Contagem de fotos, vídeos e áudios de uma coleta.
@immutable
class RunMediaCounts {
  final int photos;
  final int videos;
  final int audios;

  const RunMediaCounts({
    this.photos = 0,
    this.videos = 0,
    this.audios = 0,
  });

  static const empty = RunMediaCounts();
}

@immutable
class RunListItem {
  final int id;
  final String title;
  final DateTime createdAt;
  final DateTime? endedAt;
  final double km;
  final double initialOdometer;
  final double sizeMb;
  final bool isFinished;
  final int accelerometerSampleCount;
  final int gpsPointCount;
  final int mediaCount;
  final int photoCount;
  final int videoCount;
  final int audioCount;
  final int durationSeconds;
  final int? vehicleId;
  final String? deviceManufacturer;
  final String? deviceModel;
  final int? initialBatteryPercent;
  final String? notes;

  const RunListItem({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.km,
    required this.sizeMb,
    required this.isFinished,
    this.endedAt,
    this.initialOdometer = 0.0,
    this.accelerometerSampleCount = 0,
    this.gpsPointCount = 0,
    this.mediaCount = 0,
    this.photoCount = 0,
    this.videoCount = 0,
    this.audioCount = 0,
    this.durationSeconds = 0,
    this.vehicleId,
    this.deviceManufacturer,
    this.deviceModel,
    this.initialBatteryPercent,
    this.notes,
  });

  double get finalOdometer => initialOdometer + km;

  /// "Fabricante Modelo" do aparelho, ou "Não registrado".
  String get deviceLabel {
    final label = [deviceManufacturer, deviceModel]
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .join(' ');
    return label.isEmpty ? 'Não registrado' : label;
  }

  String get dateLabel => formatRunDate(createdAt);

  String get metrics =>
      '${formatDecimal(km)} km • ${formatDecimal(sizeMb)} MB'
          '${isFinished ? '' : ' • Incompleta'}';
}

String formatDecimal(double value) =>
    value.toStringAsFixed(1).replaceAll('.', ',');

String formatRunDate(DateTime utcOrLocal, {DateTime? now}) {
  const months = [
    'jan',
    'fev',
    'mar',
    'abr',
    'mai',
    'jun',
    'jul',
    'ago',
    'set',
    'out',
    'nov',
    'dez',
  ];
  final date = utcOrLocal.toLocal();
  final today = now ?? DateTime.now();
  final hh = date.hour.toString().padLeft(2, '0');
  final mm = date.minute.toString().padLeft(2, '0');

  final dayOnly = DateTime(date.year, date.month, date.day);
  final todayOnly = DateTime(today.year, today.month, today.day);
  final diff = todayOnly.difference(dayOnly).inDays;

  if (diff == 0) return 'Hoje, $hh:$mm';
  if (diff == 1) return 'Ontem, $hh:$mm';
  final base = '${date.day} ${months[date.month - 1]}';
  return date.year == today.year
      ? '$base, $hh:$mm'
      : '$base ${date.year}, $hh:$mm';
}

/// Observa o banco Drift e expõe as coletas gravadas para a tela de Dados.
class DadosViewModel extends ChangeNotifier {
  // Estimativa de bytes por linha CSV exportada (amostra / ponto GPS).
  static const _bytesPerSensorSample = 64;
  static const _bytesPerGpsPoint = 80;

  final RunDao _dao;
  final RunExportService _exportService;
  final Future<Directory> Function() _documentsDirectory;

  StreamSubscription<List<Run>>? _subscription;
  int _generation = 0;
  bool _disposed = false;

  List<RunListItem> _items = const [];
  bool _isLoading = true;
  Object? _error;

  // Progresso (0.0–1.0) das exportações em andamento, por id de coleta.
  final Map<int, double> _exportProgress = {};

  DadosViewModel(
      this._dao,
      this._exportService, {
        Future<Directory> Function()? documentsDirectory,
      }) : _documentsDirectory =
      documentsDirectory ?? getApplicationDocumentsDirectory {
    _listen();
  }

  List<RunListItem> get items => _items;
  bool get isLoading => _isLoading;
  Object? get error => _error;
  bool isExporting(int runId) => _exportProgress.containsKey(runId);
  double? exportProgress(int runId) => _exportProgress[runId];
  double get totalMb => _items.fold(0, (sum, r) => sum + r.sizeMb);

  void _listen() {
    _subscription?.cancel();
    _isLoading = true;
    _error = null;
    _subscription = _dao.watchAllRuns().listen(
      _onRuns,
      onError: (Object e) {
        _error = e;
        _isLoading = false;
        _notify();
      },
    );
  }

  /// Reinicia a observação (usado pelo "puxar para atualizar" e por "tentar novamente").
  Future<void> refresh() async {
    final runs = await _dao.getAllRuns();
    await _onRuns(runs);
  }

  void retry() => _listen();

  /// Busca as coordenadas GPS inicial e final de um ensaio específico para o modal de detalhes (SP2-07).
  Future<RunGpsCoordinatesSummary> getRunGpsCoordinates(int runId) async {
    try {
      final db = _dao.attachedDatabase;
      final firstPoint =
      await (db.select(db.gpsPointsTable)
        ..where((t) => t.runId.equals(runId))
        ..orderBy([
              (t) => OrderingTerm(
            expression: t.recordedAt,
            mode: OrderingMode.asc,
          ),
              (t) => OrderingTerm(expression: t.id, mode: OrderingMode.asc),
        ])
        ..limit(1))
          .getSingleOrNull();

      final lastPoint =
      await (db.select(db.gpsPointsTable)
        ..where((t) => t.runId.equals(runId))
        ..orderBy([
              (t) => OrderingTerm(
            expression: t.recordedAt,
            mode: OrderingMode.desc,
          ),
              (t) =>
              OrderingTerm(expression: t.id, mode: OrderingMode.desc),
        ])
        ..limit(1))
          .getSingleOrNull();

      return RunGpsCoordinatesSummary(
        startLatitude: firstPoint?.latitude,
        startLongitude: firstPoint?.longitude,
        endLatitude: lastPoint?.latitude,
        endLongitude: lastPoint?.longitude,
      );
    } catch (_) {
      return const RunGpsCoordinatesSummary();
    }
  }

  /// Nome do veículo usado na coleta (ex.: "Hilux • ABC-1234"), ou `null`.
  Future<String?> getRunVehicleLabel(int? vehicleId) async {
    if (vehicleId == null) return null;
    try {
      final v = await _dao.attachedDatabase.vehicleDao.getVehicleById(
        vehicleId,
      );
      final plate = v.licensePlate.trim();
      return plate.isEmpty ? v.name : '${v.name} • $plate';
    } catch (_) {
      // Veículo removido do banco.
      return null;
    }
  }

  /// Conta fotos e vídeos por coleta a partir dos registros de mídia.
  Future<Map<int, RunMediaCounts>> _mediaCountsByRun(List<Run> runs) async {
    final result = <int, RunMediaCounts>{};
    if (runs.isEmpty) return result;
    final runIdsWithMedia = <int>[
      for (final r in runs)
        if (r.mediaCount > 0) r.id,
    ];
    try {
      final db = _dao.attachedDatabase;
      final records = runIdsWithMedia.isEmpty
          ? await db.select(db.mediaRecordsTable).get()
          : await (db.select(
              db.mediaRecordsTable,
            )..where((t) => t.runId.isIn(runIdsWithMedia))).get();
      final photos = <int, int>{};
      final videos = <int, int>{};
      final audios = <int, int>{};
      for (final m in records) {
        final type = m.mediaType.toLowerCase();
        if (type.contains('video')) {
          videos[m.runId] = (videos[m.runId] ?? 0) + 1;
        } else if (type.contains('audio')) {
          audios[m.runId] = (audios[m.runId] ?? 0) + 1;
        } else {
          photos[m.runId] = (photos[m.runId] ?? 0) + 1;
        }
      }
      for (final run in runs) {
        result[run.id] = RunMediaCounts(
          photos: photos[run.id] ?? 0,
          videos: videos[run.id] ?? 0,
          audios: audios[run.id] ?? 0,
        );
      }
    } catch (_) {
      // Falha na contagem não deve impedir a listagem.
    }
    return result;
  }

  Future<void> _onRuns(List<Run> runs) async {
    // Descarta resultados antigos caso chegue um evento novo durante o cálculo de tamanho.
    final generation = ++_generation;
    final sizes = await _mediaSizesByRun(runs);
    final mediaCounts = await _mediaCountsByRun(runs);
    if (_disposed || generation != _generation) return;

    _items = runs
        .map((r) {
      final dataBytes =
          r.accelerometerSampleCount * _bytesPerSensorSample +
              r.gpsPointCount * _bytesPerGpsPoint;
      final totalBytes = dataBytes + (sizes[r.id] ?? 0);
      return RunListItem(
        id: r.id,
        title: (r.title?.trim().isNotEmpty ?? false)
            ? r.title!.trim()
            : 'Coleta #${r.id}',
        createdAt: r.recordedAt,
        endedAt: r.endedAt,
        km: r.distanceKm,
        initialOdometer: r.odometer,
        sizeMb: totalBytes / (1024 * 1024),
        isFinished: r.endedAt != null,
        accelerometerSampleCount: r.accelerometerSampleCount,
        gpsPointCount: r.gpsPointCount,
        mediaCount: r.mediaCount,
        photoCount: (mediaCounts[r.id] ?? RunMediaCounts.empty).photos,
        videoCount: (mediaCounts[r.id] ?? RunMediaCounts.empty).videos,
        audioCount: (mediaCounts[r.id] ?? RunMediaCounts.empty).audios,
        vehicleId: r.vehicleId,
        durationSeconds: r.durationSeconds,
        deviceManufacturer: r.deviceManufacturer,
        deviceModel: r.deviceModel,
        initialBatteryPercent: r.initialBatteryPercent,
        notes: r.notes,
      );
    })
        .toList(growable: false);
    _isLoading = false;
    _error = null;
    _notify();
  }

  /// Soma o tamanho real das mídias gravadas em `<documentos>/roadify/runs/<id>/`.
  Future<Map<int, int>> _mediaSizesByRun(List<Run> runs) async {
    final result = <int, int>{};
    try {
      final root = p.join(
        (await _documentsDirectory()).path,
        'roadify',
        'runs',
      );
      for (final run in runs) {
        if (run.mediaCount == 0) continue;
        final dir = Directory(p.join(root, run.id.toString()));
        if (!await dir.exists()) continue;
        var total = 0;
        await for (final entity in dir.list(
          recursive: true,
          followLinks: false,
        )) {
          if (entity is File) {
            try {
              total += await entity.length();
            } on FileSystemException {
              // Arquivo removido durante a leitura: ignora.
            }
          }
        }
        result[run.id] = total;
      }
    } catch (_) {
      // Falha ao ler o disco não deve impedir a listagem.
    }
    return result;
  }

  /// Carrega rota completa, mídias georreferenciadas, dados cruzados e especificações dos sensores.
  Future<RunInspectionData> getRunInspectionData(int runId) =>
      RunDetailsLoader.load(_dao.attachedDatabase, runId);

  /// Exporta as especificações dos sensores utilizados na coleta no formato escolhido (CSV/TXT/JSON).
  Future<String?> exportSensorSpecs(int runId, SensorSpecFormat format) =>
      _exportService.exportSensorSpecsFile(runId, format: format);

  /// Gera o ZIP da coleta e pede ao usuário onde salvá-lo.
  /// Retorna o caminho salvo, ou `null` se foi cancelado (ou já havia exportação em curso).
  /// Erros são propagados para a UI exibir a mensagem.
  Future<String?> exportRun(int runId) async {
    if (isExporting(runId)) return null;
    _exportProgress[runId] = 0;
    _notify();
    try {
      return await _exportService.exportRun(
        runId,
        onProgress: (progress) {
          // Evita redesenhar a tela a cada página de CSV: só notifica a cada ~1%.
          final previous = _exportProgress[runId] ?? 0;
          if (progress - previous >= 0.01 || progress >= 1.0) {
            _exportProgress[runId] = progress;
            _notify();
          }
        },
      );
    } finally {
      _exportProgress.remove(runId);
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    super.dispose();
  }
}