import 'package:battery_plus/battery_plus.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roadify_app/core/database/app_database.dart';
import 'package:roadify_app/core/device/device_hardware_service.dart';
import 'package:roadify_app/core/theme/app_colors.dart';
import 'package:roadify_app/core/theme/app_theme.dart';
import 'package:roadify_app/core/theme/theme_controller.dart';
import 'package:roadify_app/features/home/models/device_health_state.dart';
import 'package:roadify_app/features/home/presentation/home_screen.dart';
import 'package:roadify_app/features/home/viewmodel/home_health_viewmodel.dart';
import 'package:roadify_app/features/veiculos/viewmodels/vehicle_viewmodel.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'HomeScreen: remove escala de qualidade e sincronização em nuvem, exibe últimas coletas locais',
    (tester) async {
      final controller = ThemeController();

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            themeController: controller,
            onStartCollection: () {},
          ),
        ),
      );

      // 1. Escala de qualidade do pavimento DEVE estar removida
      expect(find.text('Escala de Qualidade do Pavimento'), findsNothing);

      // 2. Card e ícones de sincronização em nuvem DEVEM estar removidos (app standalone)
      expect(find.text('Sincronização em Nuvem'), findsNothing);
      expect(find.byIcon(Icons.cloud_done_rounded), findsNothing);
      expect(find.byIcon(Icons.cloud_upload_outlined), findsNothing);

      // 3. Seção "Últimas Coletas" DEVE estar presente
      expect(find.text('Últimas Coletas'), findsOneWidget);

      // 4. Cards de coletas com dados essenciais
      expect(find.text('BR-101 • Trecho Norte'), findsOneWidget);
      expect(find.text('Av. Paulista • Leste'), findsOneWidget);
    },
  );

  testWidgets(
    'HomeScreen: card de armazenamento não transborda (sem overflow) em tela de celular estreita (320px)',
    (tester) async {
      tester.view.physicalSize = const Size(320 * 2.0, 640 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = ThemeController();

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            themeController: controller,
            onStartCollection: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Renderiza e verifica que os textos reais de fallback estão presentes sem overflow
      expect(find.text('Armazenamento do Aparelho'), findsOneWidget);
      expect(find.text('86,0 GB de 128,0 GB usados'), findsOneWidget);
      expect(find.text('0 coletas armazenadas'), findsOneWidget);
      expect(find.text('42,0 GB disponíveis'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'HomeScreen: exibe dados reais do aparelho e contagem real de coletas no banco',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      await db.runDao.insertRun(
        RunsTableCompanion.insert(
          recordedAt: Value(DateTime.utc(2026, 5, 10, 12)),
          odometer: const Value(100),
          distanceKm: const Value(4.5),
          durationSeconds: const Value(300),
          accelerometerSampleCount: const Value(1000),
          gpsPointCount: const Value(50),
          mediaCount: const Value(0),
        ),
      );

      final hardware = DeviceHardwareService(
        storageInfoProvider: () async => const DeviceStorageInfo(
          totalBytes: 64 * 1024 * 1024 * 1024,
          availableBytes: 44 * 1024 * 1024 * 1024,
          usedBytes: 20 * 1024 * 1024 * 1024,
          isFromHardware: true,
        ),
      );
      final controller = ThemeController();

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            themeController: controller,
            runDao: db.runDao,
            hardwareService: hardware,
            onStartCollection: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('20,0 GB de 64,0 GB usados'), findsOneWidget);
      expect(find.text('1 coleta armazenada'), findsOneWidget);
      expect(find.text('44,0 GB disponíveis'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets(
    'HomeScreen: botão Iniciar Coleta em Pista possui alto contraste e ícone visível nos modos claro e escuro',
    (tester) async {
      bool iniciouColeta = false;
      final controller = ThemeController();

      // 1. Modo Claro
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: HomeScreen(
            themeController: controller,
            onStartCollection: () => iniciouColeta = true,
          ),
        ),
      );

      final botaoIniciar = find.text('Iniciar Coleta em Pista');
      expect(botaoIniciar, findsOneWidget);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);

      await tester.tap(botaoIniciar);
      await tester.pump();
      expect(iniciouColeta, isTrue);

      // 2. Modo Escuro
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: ThemeMode.dark,
          home: HomeScreen(
            themeController: controller,
            onStartCollection: () {},
          ),
        ),
      );

      expect(find.text('Iniciar Coleta em Pista'), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      final logoBadge = tester.widget<Container>(
        find.byKey(const ValueKey('home-brand-logo-badge')),
      );
      final logoDecoration = logoBadge.decoration as BoxDecoration;
      expect(logoDecoration.color, equals(AppColors.primary));
      expect(logoDecoration.color, isNot(equals(AppColors.limeAccent)));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SP2-02: HomeScreen exibe Card de Bateria, Indicador de GPS (forte/médio/fraco) com raio em metros e Alerta de Bateria Baixa',
    (tester) async {
      final controller = ThemeController();
      final healthVm = HomeHealthViewModel(
        autoStart: false,
        initialState: const DeviceHealthState(
          batteryLevel: 76,
          batteryState: BatteryState.charging,
          gpsAccuracyMeters: 3.8,
          isGpsServiceEnabled: true,
        ),
      );
      addTearDown(healthVm.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            themeController: controller,
            onStartCollection: () {},
            healthViewModel: healthVm,
          ),
        ),
      );

      // 1. Card de bateria com percentual real e status de carregamento
      expect(
        find.byKey(const ValueKey('home-battery-health-card')),
        findsOneWidget,
      );
      expect(find.text('76%'), findsOneWidget);
      expect(find.text('Carregando'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('low-battery-alert-banner')),
        findsNothing,
      );

      // 2. Indicador de precisão do sinal GPS Forte com raio de incerteza em metros
      expect(
        find.byKey(const ValueKey('home-gps-health-card')),
        findsOneWidget,
      );
      expect(find.text('± 3,8 m'), findsOneWidget);
      expect(find.text('Sinal: Forte'), findsOneWidget);

      // 3. Atualiza GPS para Médio (16,5 m) e Fraco (38,0 m)
      healthVm.updateGpsAccuracy(16.5);
      await tester.pump();
      expect(find.text('± 16,5 m'), findsOneWidget);
      expect(find.text('Sinal: Médio'), findsOneWidget);

      healthVm.updateGpsAccuracy(38.0);
      await tester.pump();
      expect(find.text('± 38,0 m'), findsOneWidget);
      expect(find.text('Sinal: Fraco'), findsOneWidget);

      // 4. Atualiza bateria abaixo do limite seguro (< 20%) e valida alerta visual
      healthVm.updateBattery(level: 14, state: BatteryState.discharging);
      await tester.pump();
      expect(find.text('14%'), findsOneWidget);
      expect(find.text('Descarregando'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('low-battery-alert-banner')),
        findsOneWidget,
      );
      expect(
        find.textContaining('Bateria abaixo do limite seguro (14%)'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'HomeScreen: card Nova Vistoria exibe último veículo utilizado e abre modal para selecionar veículo cadastrado',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      // Cadastra dois veículos: o primeiro é marcado como padrão automaticamente,
      // mas o segundo foi utilizado na última coleta registrada.
      final firstVehicleId = await db.vehicleDao.insertVehicle(
        VehiclesCompanion.insert(
          name: 'Caminhonete 01',
          model: 'Toyota Hilux',
          licensePlate: 'ABC1234',
          defaultOdometer: 10000,
          year: 2022,
        ),
      );
      final secondVehicleId = await db.vehicleDao.insertVehicle(
        VehiclesCompanion.insert(
          name: 'Viatura 02',
          model: 'Fiat Strada',
          licensePlate: 'XYZ9876',
          defaultOdometer: 25000,
          year: 2024,
        ),
      );

      // Registra uma coleta recente utilizando o segundo veículo (Viatura 02)
      await db.runDao.insertRun(
        RunsTableCompanion.insert(
          title: const Value('BR-116 • Sul'),
          recordedAt: Value(DateTime(2026, 11, 18, 14, 0)),
          vehicleId: Value(secondVehicleId),
          odometer: const Value(25000),
          distanceKm: const Value(12.4),
        ),
      );

      final vehicleVm = VehicleViewModel(db.vehicleDao);
      addTearDown(vehicleVm.dispose);
      final controller = ThemeController();

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            themeController: controller,
            onStartCollection: () {},
            runDao: db.runDao,
            vehicleViewModel: vehicleVm,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Verifica que o card "Nova Vistoria" exibe o último veículo utilizado (Viatura 02)
      expect(
        find.text('VEÍCULO: Viatura 02 (XYZ9876)'),
        findsOneWidget,
      );

      // 2. Clica no veículo dentro do card de Nova Vistoria para abrir o modal de seleção
      final vehicleChip = find.byKey(
        const ValueKey('home-select-vehicle-chip'),
      );
      expect(vehicleChip, findsOneWidget);
      await tester.tap(vehicleChip);
      await tester.pumpAndSettle();

      // 3. Verifica que o modal de seleção de veículos abriu com os veículos cadastrados
      expect(
        find.byKey(const ValueKey('vehicle-selection-modal')),
        findsOneWidget,
      );
      expect(find.text('Selecione o veículo'), findsOneWidget);
      expect(find.text('Caminhonete 01'), findsOneWidget);
      expect(find.text('Viatura 02'), findsOneWidget);

      // 4. Seleciona "Caminhonete 01" no modal
      await tester.tap(find.text('Caminhonete 01'));
      await tester.pumpAndSettle();

      // 5. Modal fecha e o card de Nova Vistoria passa a exibir o veículo selecionado
      expect(
        find.byKey(const ValueKey('vehicle-selection-modal')),
        findsNothing,
      );
      expect(
        find.text('VEÍCULO: Caminhonete 01 (ABC1234)'),
        findsOneWidget,
      );
      expect(vehicleVm.lastUsedVehicleId, equals(firstVehicleId));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets(
    'HomeScreen: exibe somente as 3 últimas coletas e abre o modal de detalhes ao clicar em uma coleta',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      // Insere 5 coletas em datas crescentes
      for (var i = 1; i <= 5; i++) {
        await db.runDao.insertRun(
          RunsTableCompanion.insert(
            title: Value('Rodovia Teste #$i'),
            recordedAt: Value(DateTime(2026, 11, 10 + i, 10, 0)),
            endedAt: Value(DateTime(2026, 11, 10 + i, 10, 30)),
            odometer: Value(10000.0 + i * 100),
            distanceKm: Value(10.0 + i),
            durationSeconds: const Value(1800),
            accelerometerSampleCount: const Value(50000),
            gpsPointCount: const Value(500),
          ),
        );
      }

      final controller = ThemeController();

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            themeController: controller,
            onStartCollection: () {},
            runDao: db.runDao,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Somente as 3 últimas coletas (#5, #4, #3) devem ser exibidas
      expect(find.text('Rodovia Teste #5'), findsOneWidget);
      expect(find.text('Rodovia Teste #4'), findsOneWidget);
      expect(find.text('Rodovia Teste #3'), findsOneWidget);
      expect(find.text('Rodovia Teste #2'), findsNothing);
      expect(find.text('Rodovia Teste #1'), findsNothing);

      // Ao clicar em uma coleta, abre o modal correspondente com os detalhes daquela coleta
      final targetCard = find.text('Rodovia Teste #5');
      await tester.ensureVisible(targetCard);
      await tester.tap(targetCard);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('run-details-bottom-sheet')),
        findsOneWidget,
      );
      expect(find.text('Odômetro e Distância'), findsOneWidget);
      expect(find.text('10500,0 km'), findsOneWidget);
      expect(find.text('15,0 km'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('close-run-details-button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('run-details-bottom-sheet')),
        findsNothing,
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );
}
