import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:drift/drift.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:roadify_app/core/database/app_database.dart';
import 'package:roadify_app/core/database/timestamp_extensions.dart';
import 'package:roadify_app/features/dados/services/offline_map_tile_bundler.dart';
import 'package:roadify_app/features/dados/services/run_details_loader.dart';
import 'package:roadify_app/features/dados/services/run_html_report_generator.dart';
import 'package:roadify_app/features/dados/services/sensor_specs_serializer.dart';

class RunExportService {
  static const _pageSize = 5000;

  final AppDatabase _db;
  final Future<Directory> Function() _temporaryDirectory;
  final Future<String?> Function(String sourcePath, String fileName)
      _saveToDevice;
  final Future<Uint8List?> Function(int z, int x, int y)? tileFetcher;

  RunExportService(
    this._db, {
    Future<Directory> Function()? temporaryDirectory,
    Future<String?> Function(String sourcePath, String fileName)? saveToDevice,
    this.tileFetcher,
  }) : _temporaryDirectory = temporaryDirectory ?? getTemporaryDirectory,
       _saveToDevice = saveToDevice ?? _defaultSaveToDevice;

  static Future<String?> _defaultSaveToDevice(
    String sourcePath,
    String fileName,
  ) {
    return FlutterFileDialog.saveFile(
      params: SaveFileDialogParams(
        sourceFilePath: sourcePath,
        fileName: fileName,
      ),
    );
  }

  /// Exporta isoladamente o arquivo de especificações dos sensores em CSV, TXT ou JSON.
  Future<String?> exportSensorSpecsFile(
    int runId, {
    required SensorSpecFormat format,
  }) async {
    final run = await _db.runDao.getRunById(runId);
    if (run == null) {
      throw StateError('A coleta #$runId não foi encontrada.');
    }
    final snapshot = SensorSpecsSerializer.fromRunFallback(run);
    final content = SensorSpecsSerializer.formatAs(snapshot, format);
    final tempRoot = p.join(
      (await _temporaryDirectory()).path,
      'roadify_export',
    );
    await Directory(tempRoot).create(recursive: true);
    final fileName = 'sensor_specs_coleta_${run.id}.${format.extension}';
    final tempFile = File(p.join(tempRoot, fileName));
    try {
      await tempFile.writeAsString(content);
      return await _saveToDevice(tempFile.path, fileName);
    } finally {
      try {
        if (await tempFile.exists()) await tempFile.delete();
      } catch (_) {}
    }
  }

  Future<String?> exportRun(
    int runId, {
    void Function(double progress)? onProgress,
  }) async {
    final run = await _db.runDao.getRunById(runId);
    if (run == null) {
      throw StateError('A coleta #$runId não foi encontrada.');
    }

    final rootName = 'coleta_${run.id}_${_stamp(run.recordedAt)}';
    final tempRoot = p.join(
      (await _temporaryDirectory()).path,
      'roadify_export',
    );
    final workDir = Directory(p.join(tempRoot, rootName));
    final zipFile = File(p.join(tempRoot, '$rootName.zip'));

    try {
      if (await workDir.exists()) await workDir.delete(recursive: true);
      if (await zipFile.exists()) await zipFile.delete();
      await workDir.create(recursive: true);

      final expectedRows =
          (run.accelerometerSampleCount + run.gpsPointCount).clamp(1, 1 << 62);
      var writtenRows = 0;
      void rowsWritten(int n) {
        writtenRows += n;
        onProgress?.call((writtenRows / expectedRows * 0.85).clamp(0.0, 0.85));
      }

      final entries = <_ZipEntry>[];
      final vehicleLabel = await _resolveVehicleLabel(run.vehicleId);
      final sensorSpecs = SensorSpecsSerializer.fromRunFallback(run);

      // 1. Pasta importacao_plataforma_web/ (formato .txt com ';' exigido pelo backend Web)
      final webDir = Directory(p.join(workDir.path, 'importacao_plataforma_web'));
      await webDir.create(recursive: true);
      final webAccFile = File(p.join(webDir.path, 'acc.txt'));
      final webGpsFile = File(p.join(webDir.path, 'gps.txt'));
      final webGyroFile = File(p.join(webDir.path, 'gyro.txt'));
      final webConfigFile = File(p.join(webDir.path, 'config.txt'));

      // 2. Pasta dados_completos/
      final fullDir = Directory(p.join(workDir.path, 'dados_completos'));
      await fullDir.create(recursive: true);
      final sensorCsv = File(p.join(fullDir.path, 'sensor_readings.csv'));
      final accelCsv = File(p.join(fullDir.path, 'accelerometer.csv'));
      final gyroCsv = File(p.join(fullDir.path, 'gyroscope.csv'));
      final gpsCsv = File(p.join(fullDir.path, 'gps_points.csv'));
      final mediaCsv = File(p.join(fullDir.path, 'media.csv'));
      final jsonFile = File(p.join(fullDir.path, 'run.json'));

      final sensorWrite = await _writeSensorFiles(
        sensorCsv: sensorCsv,
        accelCsv: accelCsv,
        gyroCsv: gyroCsv,
        webAccTxt: webAccFile,
        webGyroTxt: webGyroFile,
        runId: runId,
        onRows: rowsWritten,
      );
      final chartSamples = sensorWrite.chartSamples;
      entries.add(_ZipEntry(webAccFile.path, '$rootName/importacao_plataforma_web/acc.txt'));
      if (sensorWrite.hasGyroSamples) {
        entries.add(_ZipEntry(webGyroFile.path, '$rootName/importacao_plataforma_web/gyro.txt'));
      }
      entries.add(_ZipEntry(sensorCsv.path, '$rootName/dados_completos/sensor_readings.csv'));
      entries.add(_ZipEntry(accelCsv.path, '$rootName/dados_completos/accelerometer.csv'));
      entries.add(_ZipEntry(gyroCsv.path, '$rootName/dados_completos/gyroscope.csv'));

      await _writeGpsFiles(
        gpsCsv: gpsCsv,
        webGpsTxt: webGpsFile,
        runId: runId,
        onRows: rowsWritten,
      );
      entries.add(_ZipEntry(webGpsFile.path, '$rootName/importacao_plataforma_web/gps.txt'));
      entries.add(_ZipEntry(gpsCsv.path, '$rootName/dados_completos/gps_points.csv'));

      await webConfigFile.writeAsString(
        _buildWebConfigTxt(run, vehicleLabel: vehicleLabel),
      );
      entries.add(_ZipEntry(webConfigFile.path, '$rootName/importacao_plataforma_web/config.txt'));

      await jsonFile.writeAsString(
        await _buildRunJson(run, sensorSpecs: sensorSpecs, vehicleLabel: vehicleLabel),
      );
      entries.add(_ZipEntry(jsonFile.path, '$rootName/dados_completos/run.json'));

      // 3. Pasta especificacoes_sensores/
      final specsDir = Directory(p.join(workDir.path, 'especificacoes_sensores'));
      await SensorSpecsSerializer.persistRunSensorSpecFiles(
        runDir: specsDir,
        snapshot: sensorSpecs,
      );
      entries.add(_ZipEntry(
        p.join(specsDir.path, 'sensor_specs.json'),
        '$rootName/especificacoes_sensores/sensor_specs.json',
      ));
      entries.add(_ZipEntry(
        p.join(specsDir.path, 'sensor_specs.csv'),
        '$rootName/especificacoes_sensores/sensor_specs.csv',
      ));
      entries.add(_ZipEntry(
        p.join(specsDir.path, 'sensor_specs.txt'),
        '$rootName/especificacoes_sensores/sensor_specs.txt',
      ));

      // 4. Pasta midias/ + media.csv
      final mediaResult = await _writeMedia(mediaCsv, runId, rootName);
      entries.addAll(mediaResult.zipEntries);
      entries.add(_ZipEntry(mediaCsv.path, '$rootName/dados_completos/media.csv'));

      // 5. Tiles cartográficos embutidos (100% offline, sem HTTP a partir de file://) + Relatório HTML
      final inspection = await RunDetailsLoader.load(_db, runId);
      final mapCoords = <({double lat, double lon})>[
        for (final g in inspection.gpsPoints) (lat: g.latitude, lon: g.longitude),
        for (final m in inspection.mediaItems)
          if (m.hasCoordinates) (lat: m.latitude!, lon: m.longitude!),
      ];
      final rawTiles = await OfflineMapTileBundler.bundleTiles(
        points: mapCoords,
        tileFetcher: tileFetcher,
      );
      final tilesDir = Directory(p.join(workDir.path, 'mapa_tiles'));
      final bundledTilesDataUris = <String, String>{};
      if (rawTiles.isNotEmpty) {
        await tilesDir.create(recursive: true);
        for (final tile in rawTiles.entries) {
          final safeName = '${tile.key.replaceAll('/', '_')}.png';
          final tileFile = File(p.join(tilesDir.path, safeName));
          await tileFile.writeAsBytes(tile.value, flush: false);
          entries.add(_ZipEntry(tileFile.path, '$rootName/mapa_tiles/${tile.key}.png'));
          bundledTilesDataUris[tile.key] =
              'data:image/png;base64,${base64Encode(tile.value)}';
        }
      }

      final htmlMedia = <HtmlExportMediaItem>[];
      for (final c in inspection.mediaItems) {
        final rel = mediaResult.relativePathsByMediaId[c.record.id] ?? '';
        String? thumbDataUri;
        if (c.mediaType == 'photo') {
          try {
            final photoFile = File(c.record.filePath);
            if (await photoFile.exists() &&
                await photoFile.length() <= 768 * 1024) {
              final ext = p.extension(c.record.filePath).toLowerCase();
              final mime = switch (ext) {
                '.png' => 'image/png',
                '.webp' => 'image/webp',
                _ => 'image/jpeg',
              };
              final bytes = await photoFile.readAsBytes();
              thumbDataUri = 'data:$mime;base64,${base64Encode(bytes)}';
            }
          } catch (_) {}
        }
        htmlMedia.add(
          HtmlExportMediaItem(
            crossRef: c,
            relativePathInZip: rel,
            thumbnailDataUri: thumbDataUri,
          ),
        );
      }
      final htmlFile = File(p.join(workDir.path, 'relatorio_ensaio.html'));
      await htmlFile.writeAsString(
        RunHtmlReportGenerator.generate(
          run: run,
          gpsPoints: inspection.gpsPoints,
          chartReadings: chartSamples,
          mediaItems: htmlMedia,
          sensorSpecs: sensorSpecs,
          vehicleLabel: vehicleLabel,
          bundledTilesDataUris: bundledTilesDataUris,
        ),
      );
      entries.add(_ZipEntry(htmlFile.path, '$rootName/relatorio_ensaio.html'));

      // 6. Guia LEIA_ME.txt na raiz
      final readmeFile = File(p.join(workDir.path, 'LEIA_ME.txt'));
      await readmeFile.writeAsString(_buildReadmeTxt(run));
      entries.add(_ZipEntry(readmeFile.path, '$rootName/LEIA_ME.txt'));

      onProgress?.call(0.92);
      await _zip(zipFile.path, entries);

      onProgress?.call(0.97);
      final saved = await _saveToDevice(zipFile.path, '$rootName.zip');
      onProgress?.call(1.0);
      return saved;
    } finally {
      try {
        if (await workDir.exists()) await workDir.delete(recursive: true);
        if (await zipFile.exists()) await zipFile.delete();
      } catch (_) {}
    }
  }

  Future<({List<SensorReading> chartSamples, bool hasGyroSamples})> _writeSensorFiles({
    required File sensorCsv,
    required File accelCsv,
    required File gyroCsv,
    required File webAccTxt,
    required File webGyroTxt,
    required int runId,
    required void Function(int) onRows,
  }) async {
    final sensorSink = sensorCsv.openWrite();
    final accelSink = accelCsv.openWrite();
    final gyroSink = gyroCsv.openWrite();
    final webAccSink = webAccTxt.openWrite();
    final webGyroSink = webGyroTxt.openWrite();
    final chartSamples = <SensorReading>[];
    var hasGyroSamples = false;

    try {
      sensorSink.writeln(
        'datetime_local,timestamp_utc,accel_x,accel_y,accel_z,'
        'gyro_datetime_local,gyro_timestamp_utc,gyro_x,gyro_y,gyro_z',
      );
      accelSink.writeln('datetime_local,timestamp_utc,x,y,z');
      gyroSink.writeln('datetime_local,timestamp_utc,x,y,z');
      // O backend Roadify Web exige nomes contendo 'acc'/'gps'/'config' e separador ';'.
      webAccSink.writeln('x;y;z;date');
      webGyroSink.writeln('x;y;z;date');

      var lastId = 0;
      while (true) {
        final rows = await (_db.select(_db.sensorReadingsTable)
              ..where(
                (t) => t.runId.equals(runId) & t.id.isBiggerThanValue(lastId),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.id)])
              ..limit(_pageSize))
            .get();
        if (rows.isEmpty) break;

        final sensorBuf = StringBuffer();
        final accelBuf = StringBuffer();
        final gyroBuf = StringBuffer();
        final webAccBuf = StringBuffer();
        final webGyroBuf = StringBuffer();

        for (final r in rows) {
          final utc = r.preciseRecordedAtUtc;
          final isoUtc = utc.toIso8601String();
          final localDt = formatPreciseLocalDateTime(utc);
          final webDate = _formatWebBackendDate(utc);

          final gyroUtc = r.preciseGyroRecordedAtUtc;
          final gyroIsoUtc = gyroUtc?.toIso8601String() ?? '';
          final gyroLocalDt =
              gyroUtc != null ? formatPreciseLocalDateTime(gyroUtc) : '';
          final gyroWebDate =
              gyroUtc != null ? _formatWebBackendDate(gyroUtc) : webDate;

          sensorBuf
            ..write(localDt)
            ..write(',')
            ..write(isoUtc)
            ..write(',')
            ..write(r.accelerometerX)
            ..write(',')
            ..write(r.accelerometerY)
            ..write(',')
            ..write(r.accelerometerZ)
            ..write(',')
            ..write(gyroLocalDt)
            ..write(',')
            ..write(gyroIsoUtc)
            ..write(',')
            ..write(r.gyroscopeX ?? '')
            ..write(',')
            ..write(r.gyroscopeY ?? '')
            ..write(',')
            ..write(r.gyroscopeZ ?? '')
            ..write('\n');

          accelBuf
            ..write(localDt)
            ..write(',')
            ..write(isoUtc)
            ..write(',')
            ..write(r.accelerometerX)
            ..write(',')
            ..write(r.accelerometerY)
            ..write(',')
            ..write(r.accelerometerZ)
            ..write('\n');

          webAccBuf
            ..write(r.accelerometerX.toStringAsFixed(8))
            ..write(';')
            ..write(r.accelerometerY.toStringAsFixed(8))
            ..write(';')
            ..write(r.accelerometerZ.toStringAsFixed(8))
            ..write(';')
            ..write(webDate)
            ..write('\n');

          if (r.gyroscopeX != null && r.gyroscopeY != null && r.gyroscopeZ != null) {
            hasGyroSamples = true;
            gyroBuf
              ..write(gyroLocalDt)
              ..write(',')
              ..write(gyroIsoUtc)
              ..write(',')
              ..write(r.gyroscopeX)
              ..write(',')
              ..write(r.gyroscopeY)
              ..write(',')
              ..write(r.gyroscopeZ)
              ..write('\n');

            webGyroBuf
              ..write(r.gyroscopeX!.toStringAsFixed(8))
              ..write(';')
              ..write(r.gyroscopeY!.toStringAsFixed(8))
              ..write(';')
              ..write(r.gyroscopeZ!.toStringAsFixed(8))
              ..write(';')
              ..write(gyroWebDate)
              ..write('\n');
          }

          if (chartSamples.length < 1200) {
            chartSamples.add(r);
          }
        }

        sensorSink.write(sensorBuf);
        accelSink.write(accelBuf);
        gyroSink.write(gyroBuf);
        webAccSink.write(webAccBuf);
        webGyroSink.write(webGyroBuf);
        lastId = rows.last.id;
        onRows(rows.length);
        if (rows.length < _pageSize) break;
      }
    } finally {
      await sensorSink.close();
      await accelSink.close();
      await gyroSink.close();
      await webAccSink.close();
      await webGyroSink.close();
    }
    return (chartSamples: chartSamples, hasGyroSamples: hasGyroSamples);
  }

  Future<void> _writeGpsFiles({
    required File gpsCsv,
    required File webGpsTxt,
    required int runId,
    required void Function(int) onRows,
  }) async {
    final gpsSink = gpsCsv.openWrite();
    final webGpsSink = webGpsTxt.openWrite();

    try {
      gpsSink.writeln(
        'datetime_local,timestamp_utc,latitude,longitude,altitude_m,'
        'speed_mps,speed_kmh,heading_deg,accuracy_m',
      );
      // Formato exato esperado pelo backend Roadify Web
      webGpsSink.writeln('lat;lon;kmh;date');

      var lastId = 0;
      while (true) {
        final rows = await (_db.select(_db.gpsPointsTable)
              ..where(
                (t) => t.runId.equals(runId) & t.id.isBiggerThanValue(lastId),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.id)])
              ..limit(_pageSize))
            .get();
        if (rows.isEmpty) break;

        final gpsBuf = StringBuffer();
        final webGpsBuf = StringBuffer();

        for (final r in rows) {
          final utc = r.preciseRecordedAtUtc;
          final isoUtc = utc.toIso8601String();
          final localDt = formatPreciseLocalDateTime(utc);
          final kmh = r.speedMetersPerSecond != null && r.speedMetersPerSecond!.isFinite
              ? (r.speedMetersPerSecond! * 3.6)
              : 0.0;

          gpsBuf
            ..write(localDt)
            ..write(',')
            ..write(isoUtc)
            ..write(',')
            ..write(r.latitude)
            ..write(',')
            ..write(r.longitude)
            ..write(',')
            ..write(r.altitudeMeters ?? '')
            ..write(',')
            ..write(r.speedMetersPerSecond ?? '')
            ..write(',')
            ..write(kmh.toStringAsFixed(2))
            ..write(',')
            ..write(r.headingDegrees ?? '')
            ..write(',')
            ..write(r.accuracyMeters ?? '')
            ..write('\n');

          webGpsBuf
            ..write(r.latitude)
            ..write(';')
            ..write(r.longitude)
            ..write(';')
            ..write(kmh.toStringAsFixed(2))
            ..write(';')
            ..write(_formatWebBackendDate(utc))
            ..write('\n');
        }

        gpsSink.write(gpsBuf);
        webGpsSink.write(webGpsBuf);
        lastId = rows.last.id;
        onRows(rows.length);
        if (rows.length < _pageSize) break;
      }
    } finally {
      await gpsSink.close();
      await webGpsSink.close();
    }
  }

  Future<({List<_ZipEntry> zipEntries, Map<int, String> relativePathsByMediaId})>
      _writeMedia(File csv, int runId, String rootName) async {
    final records = await (_db.select(_db.mediaRecordsTable)
          ..where((t) => t.runId.equals(runId))
          ..orderBy([(t) => OrderingTerm.asc(t.recordedAt)]))
        .get();

    final entries = <_ZipEntry>[];
    final relativePathsByMediaId = <int, String>{};
    final usedNames = <String>{};
    final sink = csv.openWrite();

    try {
      sink.writeln(
        'datetime_local,timestamp_utc,type,file_in_zip,latitude,longitude,'
        'odometer_km,altitude_m,speed_mps,accuracy_m',
      );
      for (final m in records) {
        final utc = m.preciseRecordedAtUtc;
        var fileInZip = '';
        final source = File(m.filePath);
        if (await source.exists()) {
          var name = p.basename(m.filePath);
          if (!usedNames.add(name)) {
            name = '${m.id}_$name';
            usedNames.add(name);
          }
          final subfolder = switch (m.mediaType.toLowerCase()) {
            'video' => 'midias/videos',
            'audio' => 'midias/audios',
            _ => 'midias/fotos',
          };
          fileInZip = '$subfolder/$name';
          entries.add(_ZipEntry(source.path, '$rootName/$fileInZip'));
          relativePathsByMediaId[m.id] = fileInZip;
        }
        sink.writeln([
          formatPreciseLocalDateTime(utc),
          utc.toIso8601String(),
          _csvEscape(m.mediaType),
          _csvEscape(fileInZip),
          m.latitude ?? '',
          m.longitude ?? '',
          m.odometerKm ?? '',
          m.altitudeMeters ?? '',
          m.speedMetersPerSecond ?? '',
          m.accuracyMeters ?? '',
        ].join(','));
      }
    } finally {
      await sink.close();
    }
    return (zipEntries: entries, relativePathsByMediaId: relativePathsByMediaId);
  }

  String _buildWebConfigTxt(Run run, {String? vehicleLabel}) {
    Map<String, dynamic> cfg = const {};
    if (run.configurationJson != null) {
      try {
        final decoded = jsonDecode(run.configurationJson!);
        if (decoded is Map<String, dynamic>) cfg = decoded;
      } catch (_) {}
    }

    String clean(String? v, String fallback) {
      final s = (v ?? '').replaceAll(';', ' ').replaceAll('\n', ' ').trim();
      return s.isEmpty ? fallback : s;
    }

    final manufacture = clean(run.deviceManufacturer, 'Desconhecido');
    final model = clean(run.deviceModel, 'Desconhecido');
    final position = clean(
      '${cfg['orientation'] ?? 'vertical'} / ${cfg['posture'] ?? 'standing'}',
      'vertical / standing',
    );
    final vehicle = clean(vehicleLabel ?? run.title, 'Nao informado');
    final mileage = run.odometer.toStringAsFixed(1);
    final gpsHz = (cfg['gpsFrequencyHz'] as num?)?.toInt() ?? 1;
    final txGpsMs = (1000 / gpsHz.clamp(1, 10)).round();
    final txAccelHz = (cfg['accelerometerFrequencyHz'] as num?)?.toInt() ?? 200;

    return 'Manufacture;Model;Position;Vehicle;Mileage;Txgpsi;Txaccel\n'
        '$manufacture;$model;$position;$vehicle;$mileage;$txGpsMs;$txAccelHz\n';
  }

  Future<String> _buildRunJson(
    Run run, {
    required SensorSpecsSnapshot sensorSpecs,
    String? vehicleLabel,
  }) async {
    Object? configuration;
    if (run.configurationJson != null) {
      try {
        configuration = jsonDecode(run.configurationJson!);
      } catch (_) {
        configuration = run.configurationJson;
      }
    }

    Map<String, Object?>? vehicle;
    final vehicleId = run.vehicleId;
    if (vehicleId != null) {
      try {
        final v = await _db.vehicleDao.getVehicleById(vehicleId);
        vehicle = {
          'id': v.id,
          'name': v.name,
          'model': v.model,
          'licensePlate': v.licensePlate,
          'year': v.year,
          'traction': v.traction,
          'description': v.description,
        };
      } catch (_) {}
    }

    return const JsonEncoder.withIndent('  ').convert({
      'id': run.id,
      'title': run.title,
      'startedAtLocal': formatPreciseLocalDateTime(run.recordedAt),
      'startedAtUtc': run.recordedAt.toUtc().toIso8601String(),
      'endedAtLocal': run.endedAt != null
          ? formatPreciseLocalDateTime(run.endedAt!)
          : null,
      'endedAtUtc': run.endedAt?.toUtc().toIso8601String(),
      'durationSeconds': run.durationSeconds,
      'initialOdometerKm': run.odometer,
      'distanceKm': run.distanceKm,
      'notes': run.notes,
      'device': {
        'manufacturer': run.deviceManufacturer,
        'model': run.deviceModel,
        'initialBatteryPercent': run.initialBatteryPercent,
        'initialBatteryTemperatureC': run.initialBatteryTemperatureC,
      },
      'counts': {
        'accelerometerSamples': run.accelerometerSampleCount,
        'gpsPoints': run.gpsPointCount,
        'media': run.mediaCount,
      },
      'configuration': configuration,
      'sensorSpecifications': sensorSpecs.toJson(),
      'vehicle': vehicle ?? (vehicleLabel != null ? {'label': vehicleLabel} : null),
    });
  }

  Future<String?> _resolveVehicleLabel(int? vehicleId) async {
    if (vehicleId == null) return null;
    try {
      final v = await _db.vehicleDao.getVehicleById(vehicleId);
      final plate = v.licensePlate.trim();
      return plate.isEmpty ? v.name : '${v.name} • $plate';
    } catch (_) {
      return null;
    }
  }

  String _buildReadmeTxt(Run run) {
    return '''ROADIFY MOBILE — PACOTE EXPORTADO DA COLETA #${run.id}
====================================================================

1. Visualização Offline no Computador:
   - Abra o arquivo "relatorio_ensaio.html" diretamente no navegador.
   - Funciona 100% offline com mapa interativo da rota, pins de mídias,
     gráfico triaxial do acelerômetro e especificações dos sensores.

2. Importação na Plataforma Web Roadify:
   - Utilize os arquivos .txt (formato oficial esperado pelo servidor web,
     delimitados por ';' e decimal com '.') na pasta "importacao_plataforma_web/":
       * acc.txt    -> arquivo de aceleração (x;y;z;date)
       * gps.txt    -> arquivo de GPS (lat;lon;kmh;date)
       * gyro.txt   -> arquivo de giroscópio (x;y;z;date), quando gravado
       * config.txt -> metadados de coleta/veículo (separador ';')

3. Especificações dos Sensores Utilizados:
   - Pasta "especificacoes_sensores/" com versões em:
       * sensor_specs.json
       * sensor_specs.csv
       * sensor_specs.txt

4. Dados Completos e Mídias:
   - Pasta "dados_completos/" (CSVs detalhados com data/hora completa
     local e UTC até milissegundos, além de run.json e gyroscope.csv).
   - Pasta "midias/" organizada em fotos/, videos/ e audios/.
''';
  }

  /// Formata data UTC exatamente como `%d-%m-%Y %H:%M:%S:%f` esperado por
  /// `roadify_backend-master/app/api/v1/endpoints/files.py` (evitando fração zero
  /// que pandas 1.5.3 omite ao regravar CSV).
  static String _formatWebBackendDate(DateTime utc) {
    final d = utc.toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    final micros = (d.millisecond * 1000) + d.microsecond;
    final safeMicros = micros == 0 ? 1 : micros;
    final microsStr = safeMicros.toString().padLeft(6, '0');
    return '${two(d.day)}-${two(d.month)}-${d.year} '
        '${two(d.hour)}:${two(d.minute)}:${two(d.second)}:$microsStr';
  }

  static Future<void> _zip(String zipPath, List<_ZipEntry> entries) {
    return Isolate.run(() async {
      final encoder = ZipFileEncoder();
      encoder.create(zipPath);
      try {
        for (final e in entries) {
          await encoder.addFile(File(e.sourcePath), e.pathInZip);
        }
      } finally {
        await encoder.close();
      }
    });
  }

  static String _stamp(DateTime date) {
    final d = date.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}${two(d.month)}${two(d.day)}_${two(d.hour)}${two(d.minute)}${two(d.second)}';
  }

  static String _csvEscape(String value) {
    if (value.contains(RegExp(r'[",\n\r]'))) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}

class _ZipEntry {
  final String sourcePath;
  final String pathInZip;
  const _ZipEntry(this.sourcePath, this.pathInZip);
}
