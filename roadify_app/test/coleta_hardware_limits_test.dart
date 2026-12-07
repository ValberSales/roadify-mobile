import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roadify_app/core/device/device_hardware_service.dart';
import 'package:roadify_app/core/theme/app_theme.dart';
import 'package:roadify_app/features/coleta/presentation/coleta_screen.dart';
import 'package:roadify_app/features/coleta/viewmodels/coleta_viewmodel.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'ColetaScreen desabilita sensores ausentes no aparelho e limita frequências min/max reais',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final limitedCatalog = DeviceSensorsCatalog.fallback(
        isFromHardware: true,
        gyroscopeAvailable: false,
        cameraAvailable: false,
        audioAvailable: false,
        accelMinHz: 10,
        accelMaxHz: 200,
        gpsMinHz: 1,
        gpsMaxHz: 5,
      );
      final hardwareService = DeviceHardwareService(
        sensorsCatalogProvider: () async => limitedCatalog,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: ColetaScreen(hardwareService: hardwareService),
        ),
      );
      await tester.pumpAndSettle();

      // Sensores opcionais ausentes devem exibir selo de indisponível e não possuir checkbox
      final gyroBadge = find.byKey(
        const ValueKey('sensor-giroscopio-unavailable-badge'),
      );
      await tester.ensureVisible(gyroBadge);
      await tester.pumpAndSettle();
      expect(gyroBadge, findsOneWidget);
      expect(
        find.byKey(const ValueKey('sensor-giroscopio-checkbox')),
        findsNothing,
      );

      final cameraBadge = find.byKey(
        const ValueKey('sensor-camera-unavailable-badge'),
      );
      await tester.ensureVisible(cameraBadge);
      await tester.pumpAndSettle();
      expect(cameraBadge, findsOneWidget);
      expect(
        find.byKey(const ValueKey('sensor-camera-checkbox')),
        findsNothing,
      );

      final audioBadge = find.byKey(
        const ValueKey('sensor-audio-unavailable-badge'),
      );
      await tester.ensureVisible(audioBadge);
      await tester.pumpAndSettle();
      expect(audioBadge, findsOneWidget);
      expect(
        find.byKey(const ValueKey('sensor-audio-checkbox')),
        findsNothing,
      );

      // Chips fora dos limites [10..200] do acelerômetro e [1..5] do GPS ficam desabilitados
      final chipAcc200 = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey('chip-acc-200')),
      );
      final chipAcc300 = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey('chip-acc-300')),
      );
      final chipAcc400 = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey('chip-acc-400')),
      );
      final chipAcc500 = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey('chip-acc-500')),
      );
      expect(chipAcc200.onSelected, isNotNull);
      expect(chipAcc300.onSelected, isNull);
      expect(chipAcc400.onSelected, isNull);
      expect(chipAcc500.onSelected, isNull);

      final chipGps1 = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey('chip-gps-1')),
      );
      final chipGps5 = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey('chip-gps-5')),
      );
      final chipGps10 = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey('chip-gps-10')),
      );
      expect(chipGps1.onSelected, isNotNull);
      expect(chipGps5.onSelected, isNotNull);
      expect(chipGps10.onSelected, isNull);

      // Digitar valor acima do limite máximo real (201 Hz > 200 Hz) falha na validação
      final outroAcc = find.byKey(const ValueKey('chip-acc-outro'));
      await tester.ensureVisible(outroAcc);
      await tester.tap(outroAcc);
      await tester.pumpAndSettle();

      final customInput = find.byKey(const ValueKey('input-acc-custom'));
      await tester.ensureVisible(customInput);
      await tester.enterText(customInput, '201');
      await tester.pumpAndSettle();

      expect(find.text('Use um valor entre 10 e 200 Hz.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  test(
    'ConfiguracaoColeta.validarParaGravacao bloqueia sensor indisponível e frequência fora dos limites',
    () {
      final limitedCatalog = DeviceSensorsCatalog.fallback(
        isFromHardware: true,
        gyroscopeAvailable: false,
        accelMinHz: 20,
        accelMaxHz: 200,
        gpsMinHz: 1,
        gpsMaxHz: 5,
      );

      final withUnsupportedGyro = ConfiguracaoColeta(
        sensoresSelecionados: {
          SensorColeta.acelerometro,
          SensorColeta.gps,
          SensorColeta.giroscopio,
        },
        taxaInercialHz: 100,
        taxaGpsHz: 5,
        intervaloMetros: 20,
        trecho: 'BR-282',
        identificador: 'run-limit-1',
        vehicleId: 1,
      );
      expect(
        () => withUnsupportedGyro.validarParaGravacao(catalog: limitedCatalog),
        throwsStateError,
      );

      final withOutOfRangeAccel = ConfiguracaoColeta(
        sensoresSelecionados: {
          SensorColeta.acelerometro,
          SensorColeta.gps,
        },
        taxaInercialHz: 300,
        taxaGpsHz: 5,
        intervaloMetros: 20,
        trecho: 'BR-282',
        identificador: 'run-limit-2',
        vehicleId: 1,
      );
      expect(
        () => withOutOfRangeAccel.validarParaGravacao(catalog: limitedCatalog),
        throwsStateError,
      );

      final withOutOfRangeGps = ConfiguracaoColeta(
        sensoresSelecionados: {
          SensorColeta.acelerometro,
          SensorColeta.gps,
        },
        taxaInercialHz: 100,
        taxaGpsHz: 10,
        intervaloMetros: 20,
        trecho: 'BR-282',
        identificador: 'run-limit-3',
        vehicleId: 1,
      );
      expect(
        () => withOutOfRangeGps.validarParaGravacao(catalog: limitedCatalog),
        throwsStateError,
      );

      final valid = ConfiguracaoColeta(
        sensoresSelecionados: {
          SensorColeta.acelerometro,
          SensorColeta.gps,
        },
        taxaInercialHz: 200,
        taxaGpsHz: 5,
        intervaloMetros: 20,
        trecho: 'BR-282',
        identificador: 'run-limit-ok',
        vehicleId: 1,
      );
      expect(
        () => valid.validarParaGravacao(catalog: limitedCatalog),
        returnsNormally,
      );
    },
  );
}
