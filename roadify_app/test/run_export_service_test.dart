import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:roadify_app/core/database/app_database.dart';
import 'package:roadify_app/features/coleta/viewmodels/coleta_viewmodel.dart';
import 'package:roadify_app/features/dados/services/run_export_service.dart';
import 'package:roadify_app/features/dados/services/sensor_specs_serializer.dart';

void main() {
  test(
    'RunExportService gera ZIP organizado com pasta compatível com roadify_backend-master, especificações, mídias, timestamps sub-segundo e relatório HTML 100% offline',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final workDir = await Directory.systemTemp.createTemp('roadify_export_t_');
      try {
        final vehicleId = await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(
            name: 'Hilux Teste',
            model: 'Hilux',
            licensePlate: 'XYZ1A23',
            defaultOdometer: 45000,
            year: 2024,
          ),
        );

        final startedAt = DateTime.utc(2026, 7, 1, 10, 0, 0);
        final endedAt = DateTime.utc(2026, 7, 1, 10, 5, 0);
        final config = ConfiguracaoColeta(
          sensoresSelecionados: {
            SensorColeta.acelerometro,
            SensorColeta.gps,
            SensorColeta.giroscopio,
            SensorColeta.camera,
            SensorColeta.audio,
          },
          taxaInercialHz: 200,
          taxaGpsHz: 5,
          intervaloMetros: 20,
          trecho: 'BR-376 Km 120',
          identificador: 'web-compat-01',
          vehicleId: vehicleId,
          odometroInicial: 45000,
        );
        final snapshot = SensorSpecsSerializer.buildSnapshot(
          runId: 1,
          title: 'Ensaio Exportação Completa',
          config: config,
          catalog: DeviceSensorsCatalog.fallback(),
          startedAt: startedAt,
          endedAt: endedAt,
          accelSamples: 2,
          gpsPoints: 2,
          mediaCount: 3,
          gyroSamples: 2,
          manufacturer: 'Samsung',
          model: 'Galaxy S25',
        );

        final runId = await db.runDao.insertRun(
          RunsTableCompanion.insert(
            recordedAt: Value(startedAt),
            endedAt: Value(endedAt),
            odometer: const Value(45000.0),
            distanceKm: const Value(3.25),
            durationSeconds: const Value(300),
            title: const Value('Ensaio Exportação Completa'),
            vehicleId: Value(vehicleId),
            configurationJson: Value(
              jsonEncode({
                'sensors': [
                  'acelerometro',
                  'gps',
                  'giroscopio',
                  'camera',
                  'audio',
                ],
                'accelerometerFrequencyHz': 200,
                'gpsFrequencyHz': 5,
                'gpsDistanceIntervalMeters': 20.0,
                'route': config.trecho,
                'identifier': config.identificador,
                'gyroscopeFrequencyHz': 100,
              }),
            ),
            sensorSpecsJson: Value(SensorSpecsSerializer.toJsonString(snapshot)),
            deviceManufacturer: const Value('Samsung'),
            deviceModel: const Value('Galaxy S25'),
            accelerometerSampleCount: const Value(2),
            gpsPointCount: const Value(2),
            mediaCount: const Value(3),
          ),
        );

        // Um ponto com microsegundos zerados (.000000 -> deve virar :000001 no acc.txt/gps.txt)
        // e outro com microsegundos .123456
        final tZeroMicros = DateTime.utc(2026, 7, 1, 10, 0, 1);
        final tFracMicros = DateTime.utc(2026, 7, 1, 10, 0, 2, 123, 456);

        await db.into(db.sensorReadingsTable).insert(
          SensorReadingsTableCompanion.insert(
            runId: runId,
            recordedAt: tZeroMicros,
            recordedAtMicros: Value(tZeroMicros.microsecondsSinceEpoch),
            recordedAtIso: Value(tZeroMicros.toIso8601String()),
            accelerometerX: 0.123,
            accelerometerY: -0.456,
            accelerometerZ: 9.812,
            gyroscopeX: const Value(0.011),
            gyroscopeY: const Value(-0.022),
            gyroscopeZ: const Value(0.033),
            gyroscopeRecordedAtMicros: Value(tZeroMicros.microsecondsSinceEpoch),
            gyroscopeRecordedAtIso: Value(tZeroMicros.toIso8601String()),
          ),
        );
        await db.into(db.sensorReadingsTable).insert(
          SensorReadingsTableCompanion.insert(
            runId: runId,
            recordedAt: tFracMicros,
            recordedAtMicros: Value(tFracMicros.microsecondsSinceEpoch),
            recordedAtIso: Value(tFracMicros.toIso8601String()),
            accelerometerX: 0.789,
            accelerometerY: -0.111,
            accelerometerZ: 10.150,
            gyroscopeX: const Value(0.044),
            gyroscopeY: const Value(0.055),
            gyroscopeZ: const Value(-0.066),
            gyroscopeRecordedAtMicros: Value(tFracMicros.microsecondsSinceEpoch),
            gyroscopeRecordedAtIso: Value(tFracMicros.toIso8601String()),
          ),
        );

        await db.into(db.gpsPointsTable).insert(
          GpsPointsTableCompanion.insert(
            runId: runId,
            recordedAt: tZeroMicros,
            recordedAtMicros: Value(tZeroMicros.microsecondsSinceEpoch),
            recordedAtIso: Value(tZeroMicros.toIso8601String()),
            latitude: -26.22861,
            longitude: -52.67083,
            altitudeMeters: const Value(760.0),
            speedMetersPerSecond: const Value(10.0), // 36.0 km/h
            accuracyMeters: const Value(3.5),
          ),
        );
        await db.into(db.gpsPointsTable).insert(
          GpsPointsTableCompanion.insert(
            runId: runId,
            recordedAt: tFracMicros,
            recordedAtMicros: Value(tFracMicros.microsecondsSinceEpoch),
            recordedAtIso: Value(tFracMicros.toIso8601String()),
            latitude: -26.21000,
            longitude: -52.64000,
            altitudeMeters: const Value(768.2),
            speedMetersPerSecond: const Value(20.0), // 72.0 km/h
            accuracyMeters: const Value(4.0),
          ),
        );

        // Cria mídias reais temporárias (foto PNG 1x1 válida + arquivos de vídeo e áudio)
        final photoFile = File(p.join(workDir.path, 'sample_photo.png'));
        await photoFile.writeAsBytes(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO7+f0cAAAAASUVORK5CYII=',
          ),
        );
        final videoFile = File(p.join(workDir.path, 'sample_video.mp4'));
        await videoFile.writeAsBytes(const [0, 0, 0, 24, 102, 116, 121, 112]);
        final audioFile = File(p.join(workDir.path, 'sample_audio.m4a'));
        await audioFile.writeAsBytes(const [0, 0, 0, 24, 77, 52, 65, 32]);

        await db.into(db.mediaRecordsTable).insert(
          MediaRecordsTableCompanion.insert(
            runId: runId,
            mediaType: 'photo',
            filePath: photoFile.path,
            recordedAt: tZeroMicros,
            recordedAtMicros: Value(tZeroMicros.microsecondsSinceEpoch),
            recordedAtIso: Value(tZeroMicros.toIso8601String()),
            latitude: const Value(-26.22861),
            longitude: const Value(-52.67083),
          ),
        );
        await db.into(db.mediaRecordsTable).insert(
          MediaRecordsTableCompanion.insert(
            runId: runId,
            mediaType: 'video',
            filePath: videoFile.path,
            recordedAt: tFracMicros,
            recordedAtMicros: Value(tFracMicros.microsecondsSinceEpoch),
            recordedAtIso: Value(tFracMicros.toIso8601String()),
            latitude: const Value(-26.21000),
            longitude: const Value(-52.64000),
          ),
        );
        await db.into(db.mediaRecordsTable).insert(
          MediaRecordsTableCompanion.insert(
            runId: runId,
            mediaType: 'audio',
            filePath: audioFile.path,
            recordedAt: tFracMicros,
            recordedAtMicros: Value(tFracMicros.microsecondsSinceEpoch),
            recordedAtIso: Value(tFracMicros.toIso8601String()),
            latitude: const Value(-26.21000),
            longitude: const Value(-52.64000),
          ),
        );

        // Simula tiles PNG válidos baixados no momento da exportação (>100 bytes com cabeçalho PNG)
        final fakeTilePng = Uint8List.fromList(<int>[
          0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
          ...List<int>.filled(120, 0x00),
        ]);

        String? capturedZipPath;
        final service = RunExportService(
          db,
          temporaryDirectory: () async => workDir,
          tileFetcher: (z, x, y) async => fakeTilePng,
          saveToDevice: (sourcePath, fileName) async {
            final dest = p.join(workDir.path, fileName);
            await File(sourcePath).copy(dest);
            capturedZipPath = dest;
            return dest;
          },
        );

        final exported = await service.exportRun(runId);
        expect(exported, isNotNull);
        expect(capturedZipPath, isNotNull);

        final bytes = await File(capturedZipPath!).readAsBytes();
        final archive = ZipDecoder().decodeBytes(bytes);
        ArchiveFile? findEntry(String suffix) {
          for (final f in archive.files) {
            if (f.name.endsWith(suffix)) return f;
          }
          return null;
        }

        // 1. Pasta separada e compatível com roadify_backend-master (.txt com ';' e formato '%d-%m-%Y %H:%M:%S:%f')
        final accEntry = findEntry('/importacao_plataforma_web/acc.txt');
        final gpsEntry = findEntry('/importacao_plataforma_web/gps.txt');
        final gyroEntryWeb = findEntry('/importacao_plataforma_web/gyro.txt');
        final configEntry = findEntry('/importacao_plataforma_web/config.txt');
        expect(accEntry, isNotNull);
        expect(gpsEntry, isNotNull);
        expect(gyroEntryWeb, isNotNull);
        expect(configEntry, isNotNull);

        final gyroWeb = utf8.decode(gyroEntryWeb!.content as List<int>);
        expect(gyroWeb.trim().split('\n')[0].trim(), equals('x;y;z;date'));
        expect(gyroWeb, contains('0.01100000;-0.02200000;0.03300000;01-07-2026 10:00:01:000001'));

        final accWeb = utf8.decode(accEntry!.content as List<int>);
        final accLines = accWeb.trim().split('\n');
        expect(accLines[0].trim(), equals('x;y;z;date'));
        expect(accLines[1].trim(), equals('0.12300000;-0.45600000;9.81200000;01-07-2026 10:00:01:000001'));
        expect(accLines[2].trim(), equals('0.78900000;-0.11100000;10.15000000;01-07-2026 10:00:02:123456'));

        final gpsWeb = utf8.decode(gpsEntry!.content as List<int>);
        final gpsLines = gpsWeb.trim().split('\n');
        expect(gpsLines[0].trim(), equals('lat;lon;kmh;date'));
        expect(gpsLines[1].trim(), equals('-26.22861;-52.67083;36.00;01-07-2026 10:00:01:000001'));
        expect(gpsLines[2].trim(), equals('-26.21;-52.64;72.00;01-07-2026 10:00:02:123456'));

        final configWeb = utf8.decode(configEntry!.content as List<int>);
        final configLines = configWeb.trim().split('\n');
        expect(
          configLines[0].trim(),
          equals('Manufacture;Model;Position;Vehicle;Mileage;Txgpsi;Txaccel'),
        );
        expect(configLines[1], contains('Samsung;Galaxy S25;'));

        // 2. Especificações dos sensores nos 3 formatos
        expect(findEntry('/especificacoes_sensores/sensor_specs.json'), isNotNull);
        expect(findEntry('/especificacoes_sensores/sensor_specs.csv'), isNotNull);
        expect(findEntry('/especificacoes_sensores/sensor_specs.txt'), isNotNull);

        // 3. Dados completos com datetime sub-segundo
        expect(findEntry('/dados_completos/run.json'), isNotNull);
        expect(findEntry('/dados_completos/sensor_readings.csv'), isNotNull);
        expect(findEntry('/dados_completos/accelerometer.csv'), isNotNull);
        final gyroEntry = findEntry('/dados_completos/gyroscope.csv');
        expect(gyroEntry, isNotNull);
        expect(findEntry('/dados_completos/gps_points.csv'), isNotNull);
        expect(findEntry('/dados_completos/media.csv'), isNotNull);

        final gyroCsv = utf8.decode(gyroEntry!.content as List<int>);
        expect(gyroCsv, contains('2026-07-01T10:00:02.123456Z'));
        expect(gyroCsv, contains('0.011'));

        // 4. Mídias organizadas em subpastas
        expect(findEntry('/midias/fotos/sample_photo.png'), isNotNull);
        expect(findEntry('/midias/videos/sample_video.mp4'), isNotNull);
        expect(findEntry('/midias/audios/sample_audio.m4a'), isNotNull);
        expect(findEntry('/LEIA_ME.txt'), isNotNull);

        // 5. Relatório HTML 100% offline com tiles embutidos (sem HTTP externo)
        final bundledTileFiles = archive.files
            .where((f) => f.name.contains('/mapa_tiles/') && f.name.endsWith('.png'))
            .toList();
        expect(bundledTileFiles, isNotEmpty);

        final htmlEntry = findEntry('/relatorio_ensaio.html');
        expect(htmlEntry, isNotNull);
        final html = utf8.decode(htmlEntry!.content as List<int>);
        expect(html, contains('Ensaio Exportação Completa'));
        expect(html, contains('midias/fotos/sample_photo.png'));
        expect(html, contains('data:image/png;base64,'));
        expect(html, contains('<canvas id="routeMap"'));
        expect(html, contains('<canvas id="accelChart"'));
        expect(html, isNot(contains('tile.openstreetmap.org')));
        expect(html, isNot(contains('basemaps.cartocdn.com')));
        expect(html, isNot(contains('http://')));
        expect(html, isNot(contains('https://')));

        // 6. Exportação individual das especificações dos sensores em CSV, TXT e JSON
        for (final format in SensorSpecFormat.values) {
          late String capturedContent;
          final singleService = RunExportService(
            db,
            temporaryDirectory: () async => workDir,
            saveToDevice: (sourcePath, fileName) async {
              capturedContent = await File(sourcePath).readAsString();
              return fileName;
            },
          );
          final outName = await singleService.exportSensorSpecsFile(
            runId,
            format: format,
          );
          expect(outName, equals('sensor_specs_coleta_$runId.${format.extension}'));
          expect(capturedContent, isNotEmpty);
        }
      } finally {
        await db.close();
        if (await workDir.exists()) {
          await workDir.delete(recursive: true);
        }
      }
    },
  );
}
