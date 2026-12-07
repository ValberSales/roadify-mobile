import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roadify_app/core/database/app_database.dart';
import 'package:roadify_app/core/session/background_recording_service.dart';
import 'package:roadify_app/core/theme/app_theme.dart';
import 'package:roadify_app/features/coleta/viewmodels/coleta_viewmodel.dart';
import 'package:roadify_app/features/gravacao/gravacao_screen.dart';
import 'package:roadify_app/features/gravacao/services/recording_repository.dart';

void main() {
  testWidgets(
    'GravacaoScreen inicia serviço persistente em segundo plano, atualiza tempo decorrido e finaliza coleta ao clicar em Parar coleta na notificação',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final vehicleId = await db.into(db.vehicles).insert(
        VehiclesCompanion.insert(
          name: 'Viatura BG',
          model: 'Hilux',
          licensePlate: 'BGD1234',
          defaultOdometer: 5000,
          year: 2025,
        ),
      );
      final repository = RecordingRepository(db);

      var startCalled = 0;
      var updateCalled = 0;
      var stopCalled = 0;
      String? lastTitle;
      Duration? lastElapsed;

      final bgService = BackgroundRecordingService(
        onStart: (title, startedAt, distanceKm) async {
          startCalled++;
          lastTitle = title;
        },
        onUpdate: (title, startedAt, elapsed, distanceKm) async {
          updateCalled++;
          lastElapsed = elapsed;
        },
        onStop: () async {
          stopCalled++;
        },
      );

      final config = ConfiguracaoColeta(
        sensoresSelecionados: {SensorColeta.acelerometro, SensorColeta.gps},
        taxaInercialHz: 200,
        taxaGpsHz: 5,
        intervaloMetros: 20,
        trecho: 'BR-376',
        nomeColeta: 'Ensaio Segundo Plano',
        identificador: 'bg-001',
        vehicleId: vehicleId,
        odometroInicial: 5000,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => GravacaoScreen(
                          configuracao: config,
                          repository: repository,
                          captureDeviceSensors: false,
                          backgroundRecordingService: bgService,
                        ),
                      ),
                    );
                  },
                  child: const Text('Abrir Coleta'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir Coleta'));
      await tester.pump();
      for (
        var i = 0;
        i < 20 && find.text('GRAVANDO').evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 25));
      }

      expect(startCalled, equals(1));
      expect(lastTitle, equals('Ensaio Segundo Plano'));

      // Avança mais de 1 segundo para disparar atualização da notificação persistente
      await tester.pump(const Duration(seconds: 2));
      expect(updateCalled, greaterThanOrEqualTo(1));
      expect(lastElapsed, isNotNull);

      // Usuário toca em "Parar coleta" na notificação persistente
      bgService.simulateStopFromNotification();
      await tester.pumpAndSettle();

      expect(stopCalled, greaterThanOrEqualTo(1));
      expect(find.byType(GravacaoScreen), findsNothing);

      final savedRun = (await db.select(db.runsTable).get()).single;
      expect(savedRun.endedAt, isNotNull);
      expect(savedRun.sensorSpecsJson, isNotNull);

      bgService.dispose();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
      await db.close();
    },
  );
}
