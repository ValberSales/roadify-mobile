import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roadify_app/core/database/app_database.dart';
import 'package:roadify_app/core/database/timestamp_extensions.dart';
import 'package:roadify_app/core/theme/app_theme.dart';
import 'package:roadify_app/features/coleta/viewmodels/coleta_viewmodel.dart';
import 'package:roadify_app/features/dados/presentation/dados_screen.dart';
import 'package:roadify_app/features/dados/services/run_export_service.dart';
import 'package:roadify_app/features/dados/services/sensor_specs_serializer.dart';
import 'package:roadify_app/features/dados/viewmodel/dados_viewmodel.dart';

void main() {
  testWidgets(
    'DadosScreen exibe mapa OSM da rota concluída, pins com cruzamento de sensores, datetime preciso e especificações CSV/TXT/JSON',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final startedAtUtc = DateTime.utc(2026, 6, 10, 14, 25, 10, 250);
      final endedAtUtc = DateTime.utc(2026, 6, 10, 14, 28, 45, 750);

      final snapshot = SensorSpecsSerializer.buildSnapshot(
        runId: 1,
        title: 'Trecho OSM Cruzado',
        config: ConfiguracaoColeta(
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
          trecho: 'BR-158',
          identificador: 'osm-001',
          vehicleId: 1,
        ),
        catalog: DeviceSensorsCatalog.fallback(),
        startedAt: startedAtUtc,
        endedAt: endedAtUtc,
        accelSamples: 2,
        gpsPoints: 2,
        mediaCount: 3,
        gyroSamples: 2,
        manufacturer: 'Google',
        model: 'Pixel Test',
      );

      final runId = await db.runDao.insertRun(
        RunsTableCompanion.insert(
          recordedAt: Value(startedAtUtc),
          endedAt: Value(endedAtUtc),
          odometer: const Value(1234.0),
          distanceKm: const Value(2.4),
          durationSeconds: const Value(215),
          title: const Value('Trecho OSM Cruzado'),
          accelerometerSampleCount: const Value(2),
          gpsPointCount: const Value(2),
          mediaCount: const Value(3),
          sensorSpecsJson: Value(SensorSpecsSerializer.toJsonString(snapshot)),
          deviceManufacturer: const Value('Google'),
          deviceModel: const Value('Pixel Test'),
        ),
      );

      final t1Utc = DateTime.utc(2026, 6, 10, 14, 25, 11, 250);
      final t2Utc = DateTime.utc(2026, 6, 10, 14, 26, 32, 750);

      await db.into(db.gpsPointsTable).insert(
        GpsPointsTableCompanion.insert(
          runId: runId,
          recordedAt: t1Utc,
          recordedAtMicros: Value(t1Utc.microsecondsSinceEpoch),
          recordedAtIso: Value(t1Utc.toIso8601String()),
          latitude: -26.22861,
          longitude: -52.67083,
          altitudeMeters: const Value(760.5),
          speedMetersPerSecond: const Value(12.5),
          accuracyMeters: const Value(4.2),
        ),
      );
      await db.into(db.gpsPointsTable).insert(
        GpsPointsTableCompanion.insert(
          runId: runId,
          recordedAt: t2Utc,
          recordedAtMicros: Value(t2Utc.microsecondsSinceEpoch),
          recordedAtIso: Value(t2Utc.toIso8601String()),
          latitude: -26.21500,
          longitude: -52.65100,
          altitudeMeters: const Value(765.0),
          speedMetersPerSecond: const Value(15.0),
          accuracyMeters: const Value(3.8),
        ),
      );

      await db.into(db.sensorReadingsTable).insert(
        SensorReadingsTableCompanion.insert(
          runId: runId,
          recordedAt: t1Utc,
          recordedAtMicros: Value(t1Utc.microsecondsSinceEpoch),
          recordedAtIso: Value(t1Utc.toIso8601String()),
          accelerometerX: 0.45,
          accelerometerY: -0.32,
          accelerometerZ: 9.81,
          gyroscopeX: const Value(0.12),
          gyroscopeY: const Value(-0.04),
          gyroscopeZ: const Value(0.08),
          gyroscopeRecordedAtMicros: Value(t1Utc.microsecondsSinceEpoch),
          gyroscopeRecordedAtIso: Value(t1Utc.toIso8601String()),
        ),
      );

      final photoId = await db.into(db.mediaRecordsTable).insert(
        MediaRecordsTableCompanion.insert(
          runId: runId,
          mediaType: 'photo',
          filePath: '/tmp/nonexistent_photo_crossref.jpg',
          recordedAt: t1Utc,
          recordedAtMicros: Value(t1Utc.microsecondsSinceEpoch),
          recordedAtIso: Value(t1Utc.toIso8601String()),
          latitude: const Value(-26.22861),
          longitude: const Value(-52.67083),
          odometerKm: const Value(1234.5),
          altitudeMeters: const Value(760.5),
          speedMetersPerSecond: const Value(12.5),
          accuracyMeters: const Value(4.2),
        ),
      );
      await db.into(db.mediaRecordsTable).insert(
        MediaRecordsTableCompanion.insert(
          runId: runId,
          mediaType: 'video',
          filePath: '/tmp/nonexistent_video_crossref.mp4',
          recordedAt: t2Utc,
          recordedAtMicros: Value(t2Utc.microsecondsSinceEpoch),
          recordedAtIso: Value(t2Utc.toIso8601String()),
          latitude: const Value(-26.21500),
          longitude: const Value(-52.65100),
        ),
      );
      await db.into(db.mediaRecordsTable).insert(
        MediaRecordsTableCompanion.insert(
          runId: runId,
          mediaType: 'audio',
          filePath: '/tmp/nonexistent_audio_crossref.m4a',
          recordedAt: t2Utc,
          recordedAtMicros: Value(t2Utc.microsecondsSinceEpoch),
          recordedAtIso: Value(t2Utc.toIso8601String()),
          latitude: const Value(-26.21500),
          longitude: const Value(-52.65100),
        ),
      );

      final vm = DadosViewModel(
        db.runDao,
        RunExportService(
          db,
          temporaryDirectory: () async => Directory.systemTemp,
          saveToDevice: (src, name) async => src,
        ),
        documentsDirectory: () async => Directory.systemTemp,
      );

      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.light, home: DadosScreen(viewModel: vm)),
      );
      await tester.runAsync(() => vm.refresh());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      await tester.tap(find.byKey(ValueKey('run-item-card-$runId')));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 250));

      // Mapa da rota concluída presente
      expect(
        find.byKey(const ValueKey('completed-run-route-map')),
        findsOneWidget,
      );

      // Abre mídia pelo item do strip/mapa e valida referência cruzada GPS + Acelerômetro + Giroscópio + datetime
      final mediaStrip = find.byKey(ValueKey('media-strip-item-$photoId'));
      await tester.ensureVisible(mediaStrip);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(mediaStrip);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.byKey(ValueKey('media-cross-reference-dialog-$photoId')),
        findsOneWidget,
      );
      expect(
        find.textContaining(formatPreciseLocalDateTime(t1Utc)),
        findsAtLeastNWidgets(1),
      );
      expect(find.textContaining('-26.22861, -52.67083'), findsOneWidget);
      expect(find.textContaining('0.450'), findsOneWidget);
      expect(find.textContaining('0.1200'), findsOneWidget);

      // Fecha diálogo de mídia cruzada
      await tester.tap(find.byIcon(Icons.close_rounded).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verifica seção de contadores (fotos, vídeos, áudios) e seção de especificações dos sensores
      final photoCountTile = find.byKey(
        const ValueKey('run-details-photo-count'),
      );
      await tester.scrollUntilVisible(
        photoCountTile,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(photoCountTile, findsOneWidget);
      expect(
        find.byKey(const ValueKey('run-details-video-count')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('run-details-audio-count')),
        findsOneWidget,
      );

      final specsSection = find.byKey(
        const ValueKey('run-details-sensor-specs-section'),
      );
      await tester.scrollUntilVisible(
        specsSection,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(specsSection, findsOneWidget);

      // Abre pré-visualização CSV das especificações dos sensores
      final viewCsv = find.byKey(const ValueKey('view-specs-csv'));
      await tester.ensureVisible(viewCsv);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(viewCsv);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.byKey(const ValueKey('preview-sensor-specs-dialog')),
        findsOneWidget,
      );
      expect(
        find.textContaining('run_id,sensor_id,sensor_name'),
        findsOneWidget,
      );

      // Alterna para TXT e JSON dentro do diálogo
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('preview-sensor-specs-dialog')),
          matching: find.text('TXT'),
        ),
      );
      await tester.pump();
      expect(
        find.textContaining('ESPECIFICAÇÕES TÉCNICAS DOS SENSORES'),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('preview-sensor-specs-dialog')),
          matching: find.text('JSON'),
        ),
      );
      await tester.pump();
      expect(find.textContaining('"sensorId": "acelerometro"'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('preview-sensor-specs-dialog')),
          matching: find.text('Fechar'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.takeException(), isNull);

      vm.dispose();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
      await db.close();
    },
  );
}
