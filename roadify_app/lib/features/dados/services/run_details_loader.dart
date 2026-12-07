import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:roadify_app/core/database/app_database.dart';
import 'package:roadify_app/core/database/timestamp_extensions.dart';
import 'package:roadify_app/core/device/device_hardware_service.dart';
import 'package:roadify_app/features/dados/services/sensor_specs_serializer.dart';

class CrossReferencedMediaItem {
  final MediaRecord record;
  final DateTime capturedAt;
  final double? latitude;
  final double? longitude;
  final double? odometerKm;
  final GpsPoint? nearestGps;
  final SensorReading? nearestSensor;
  final double? localAccelRms;
  final double? localAccelPeak;

  const CrossReferencedMediaItem({
    required this.record,
    required this.capturedAt,
    required this.latitude,
    required this.longitude,
    required this.odometerKm,
    this.nearestGps,
    this.nearestSensor,
    this.localAccelRms,
    this.localAccelPeak,
  });

  bool get hasCoordinates => latitude != null && longitude != null;
  String get mediaType => record.mediaType.toLowerCase();
}

class RunTelemetryDateSummary {
  final DateTime? firstAccelAt;
  final DateTime? lastAccelAt;
  final DateTime? firstGyroAt;
  final DateTime? lastGyroAt;
  final int gyroscopeSampleCount;
  final DateTime? firstGpsAt;
  final DateTime? lastGpsAt;
  final DateTime? firstPhotoAt;
  final DateTime? lastPhotoAt;
  final DateTime? firstVideoAt;
  final DateTime? lastVideoAt;
  final DateTime? firstAudioAt;
  final DateTime? lastAudioAt;
  final int photoCount;
  final int videoCount;
  final int audioCount;

  const RunTelemetryDateSummary({
    this.firstAccelAt,
    this.lastAccelAt,
    this.firstGyroAt,
    this.lastGyroAt,
    this.gyroscopeSampleCount = 0,
    this.firstGpsAt,
    this.lastGpsAt,
    this.firstPhotoAt,
    this.lastPhotoAt,
    this.firstVideoAt,
    this.lastVideoAt,
    this.firstAudioAt,
    this.lastAudioAt,
    this.photoCount = 0,
    this.videoCount = 0,
    this.audioCount = 0,
  });
}

class RunInspectionData {
  final Run? run;
  final List<GpsPoint> gpsPoints;
  final List<CrossReferencedMediaItem> mediaItems;
  final RunTelemetryDateSummary summary;
  final SensorSpecsSnapshot? sensorSpecs;

  const RunInspectionData({
    required this.run,
    required this.gpsPoints,
    required this.mediaItems,
    required this.summary,
    required this.sensorSpecs,
  });

  static const empty = RunInspectionData(
    run: null,
    gpsPoints: [],
    mediaItems: [],
    summary: RunTelemetryDateSummary(),
    sensorSpecs: null,
  );
}

class RunDetailsLoader {
  const RunDetailsLoader._();

  static Future<RunInspectionData> load(
    AppDatabase db,
    int runId, {
    DeviceSensorsCatalog? catalog,
  }) async {
    final run = await db.runDao.getRunById(runId);
    if (run == null) return RunInspectionData.empty;

    final gpsPoints = await (db.select(db.gpsPointsTable)
          ..where((t) => t.runId.equals(runId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.recordedAt),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();

    final mediaRecords = await (db.select(db.mediaRecordsTable)
          ..where((t) => t.runId.equals(runId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.recordedAt),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();

    // Consulta eficiente de primeiro e último registro inercial e contagem de giroscópio
    final firstAccel = await (db.select(db.sensorReadingsTable)
          ..where((t) => t.runId.equals(runId))
          ..orderBy([(t) => OrderingTerm.asc(t.id)])
          ..limit(1))
        .getSingleOrNull();
    final lastAccel = await (db.select(db.sensorReadingsTable)
          ..where((t) => t.runId.equals(runId))
          ..orderBy([(t) => OrderingTerm.desc(t.id)])
          ..limit(1))
        .getSingleOrNull();

    final firstGyro = await (db.select(db.sensorReadingsTable)
          ..where(
            (t) => t.runId.equals(runId) & t.gyroscopeX.isNotNull(),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.id)])
          ..limit(1))
        .getSingleOrNull();
    final lastGyro = await (db.select(db.sensorReadingsTable)
          ..where(
            (t) => t.runId.equals(runId) & t.gyroscopeX.isNotNull(),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.id)])
          ..limit(1))
        .getSingleOrNull();

    final gyroCountExp = db.sensorReadingsTable.id.count();
    final gyroCountQuery = db.selectOnly(db.sensorReadingsTable)
      ..addColumns([gyroCountExp])
      ..where(
        db.sensorReadingsTable.runId.equals(runId) &
            db.sensorReadingsTable.gyroscopeX.isNotNull(),
      );
    final gyroCount =
        await gyroCountQuery.map((row) => row.read(gyroCountExp)).getSingle() ??
        0;

    final crossMedia = <CrossReferencedMediaItem>[];
    DateTime? firstPhotoAt, lastPhotoAt;
    DateTime? firstVideoAt, lastVideoAt;
    DateTime? firstAudioAt, lastAudioAt;
    var photoCount = 0;
    var videoCount = 0;
    var audioCount = 0;

    for (final m in mediaRecords) {
      final capturedAt = m.preciseRecordedAtUtc;
      final type = m.mediaType.toLowerCase();
      if (type.contains('video')) {
        videoCount++;
        firstVideoAt ??= capturedAt;
        lastVideoAt = capturedAt;
      } else if (type.contains('audio')) {
        audioCount++;
        firstAudioAt ??= capturedAt;
        lastAudioAt = capturedAt;
      } else {
        photoCount++;
        firstPhotoAt ??= capturedAt;
        lastPhotoAt = capturedAt;
      }

      final nearestGps = _findNearestGps(gpsPoints, capturedAt);
      final lat = m.latitude ?? nearestGps?.latitude;
      final lon = m.longitude ?? nearestGps?.longitude;

      final sensorMatch = await _findSensorWindowStats(db, runId, capturedAt);

      crossMedia.add(
        CrossReferencedMediaItem(
          record: m,
          capturedAt: capturedAt,
          latitude: lat,
          longitude: lon,
          odometerKm: m.odometerKm,
          nearestGps: nearestGps,
          nearestSensor: sensorMatch.nearest,
          localAccelRms: sensorMatch.rms,
          localAccelPeak: sensorMatch.peak,
        ),
      );
    }

    final summary = RunTelemetryDateSummary(
      firstAccelAt: firstAccel?.preciseRecordedAtUtc,
      lastAccelAt: lastAccel?.preciseRecordedAtUtc,
      firstGyroAt: firstGyro?.preciseGyroRecordedAtUtc ??
          firstGyro?.preciseRecordedAtUtc,
      lastGyroAt: lastGyro?.preciseGyroRecordedAtUtc ??
          lastGyro?.preciseRecordedAtUtc,
      gyroscopeSampleCount: gyroCount,
      firstGpsAt:
          gpsPoints.isNotEmpty ? gpsPoints.first.preciseRecordedAtUtc : null,
      lastGpsAt:
          gpsPoints.isNotEmpty ? gpsPoints.last.preciseRecordedAtUtc : null,
      firstPhotoAt: firstPhotoAt,
      lastPhotoAt: lastPhotoAt,
      firstVideoAt: firstVideoAt,
      lastVideoAt: lastVideoAt,
      firstAudioAt: firstAudioAt,
      lastAudioAt: lastAudioAt,
      photoCount: photoCount,
      videoCount: videoCount,
      audioCount: audioCount,
    );

    final specs = SensorSpecsSerializer.fromRunFallback(run, catalog: catalog);

    return RunInspectionData(
      run: run,
      gpsPoints: gpsPoints,
      mediaItems: crossMedia,
      summary: summary,
      sensorSpecs: specs,
    );
  }

  /// Busca binária O(log N) pelo ponto GPS temporalmente mais próximo da captura.
  static GpsPoint? _findNearestGps(List<GpsPoint> points, DateTime target) {
    if (points.isEmpty) return null;
    final targetMicros = target.microsecondsSinceEpoch;
    var low = 0;
    var high = points.length - 1;
    while (low < high) {
      final mid = (low + high) >> 1;
      final midMicros =
          points[mid].preciseRecordedAtUtc.microsecondsSinceEpoch;
      if (midMicros < targetMicros) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    var best = points[low];
    var bestDiff =
        (best.preciseRecordedAtUtc.microsecondsSinceEpoch - targetMicros).abs();
    if (low > 0) {
      final prev = points[low - 1];
      final prevDiff =
          (prev.preciseRecordedAtUtc.microsecondsSinceEpoch - targetMicros)
              .abs();
      if (prevDiff < bestDiff) {
        best = prev;
      }
    }
    return best;
  }

  static Future<({SensorReading? nearest, double? rms, double? peak})>
      _findSensorWindowStats(
    AppDatabase db,
    int runId,
    DateTime targetUtc,
  ) async {
    final start = targetUtc.subtract(const Duration(seconds: 1));
    final end = targetUtc.add(const Duration(seconds: 1));

    var windowRows = await (db.select(db.sensorReadingsTable)
          ..where(
            (t) =>
                t.runId.equals(runId) &
                t.recordedAt.isBetweenValues(
                  start.subtract(const Duration(seconds: 1)),
                  end.add(const Duration(seconds: 1)),
                ),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.id)])
          ..limit(600))
        .get();

    if (windowRows.isEmpty) {
      final before = await (db.select(db.sensorReadingsTable)
            ..where(
              (t) =>
                  t.runId.equals(runId) &
                  t.recordedAt.isSmallerOrEqualValue(targetUtc),
            )
            ..orderBy([(t) => OrderingTerm.desc(t.id)])
            ..limit(1))
          .getSingleOrNull();
      final after = await (db.select(db.sensorReadingsTable)
            ..where(
              (t) =>
                  t.runId.equals(runId) &
                  t.recordedAt.isBiggerOrEqualValue(targetUtc),
            )
            ..orderBy([(t) => OrderingTerm.asc(t.id)])
            ..limit(1))
          .getSingleOrNull();
      windowRows = [?before, ?after];
    }

    if (windowRows.isEmpty) {
      return (nearest: null, rms: null, peak: null);
    }

    final targetMicros = targetUtc.microsecondsSinceEpoch;
    SensorReading? nearest;
    var bestDiff = 1 << 62;
    var sumSq = 0.0;
    var peak = 0.0;

    for (final row in windowRows) {
      final diff =
          (row.preciseRecordedAtUtc.microsecondsSinceEpoch - targetMicros)
              .abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        nearest = row;
      }
      final mag = math.sqrt(
        row.accelerometerX * row.accelerometerX +
            row.accelerometerY * row.accelerometerY +
            row.accelerometerZ * row.accelerometerZ,
      );
      sumSq += mag * mag;
      if (mag > peak) peak = mag;
    }

    final rms = math.sqrt(sumSq / windowRows.length);
    return (nearest: nearest, rms: rms, peak: peak);
  }
}
