# Roadify Mobile (`roadify_app`) — v1.1.0

Aplicativo móvel **standalone (offline-first)** do **Roadify**, desenvolvida em Flutter para Android e iOS, voltada à aquisição inercial, georreferenciamento via OpenStreetMap, nivelamento digital e registro multimídia de pavimentos asfálticos.

---

## Ícone e Tela de Abertura (Splash)

* `assets/images/roadify_mark.png`: símbolo oficial exibido no cabeçalho da `HomeScreen` (sobre selo verde floresta `AppColors.primary` com alto contraste nos modos Claro e Escuro).
* `assets/launcher/roadify_icon.png`: ícone quadrado opaco usado no iOS e no ícone legado do Android.
* `assets/launcher/roadify_foreground.png`: logo transparente dimensionada para a área segura do ícone adaptável do Android.

Para regenerar ícones ou splash nativos após alterar assets:

```bash
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

---

## 🎨 Sistema de Temas e Design System

O app combina **`flex_color_scheme`** com **Material 3** e `ThemeExtension` customizadas:

* **Modo Claro de Alto Contraste (Padrão):** otimizado para visibilidade sob luz solar no para-brisa (`#F8FAFC` / `#134E3F`).
* **Modo Escuro:** otimizado para condução noturna (`#09120F` / `#A3E635`).
* **Pill-Shaped Floating Dock:** barra flutuante translúcida (`BackdropFilter`) usada na navegação principal (`PillDockScaffold`) e nos controles da tela de gravação (`GravacaoScreen`).

```dart
import 'package:roadify_app/core/theme/theme_extensions.dart';

final colors = context.colors;
final typography = context.typography;
final quality = context.roadQualityColors;
final isDark = context.isDarkMode;
```

---

## 🛰️ Recursos Nativos, Segundo Plano e OpenStreetMap

* **Descoberta de Hardware (`br.edu.utfpr.roadify/device_hardware`):** consulta sensores reais (`SensorManager`, `LocationManager`, `CameraManager`, `AudioManager` / `CoreMotion`, `CoreLocation`, `AVFoundation`) e armazenamento (`StatFs` / volume resources) para habilitar somente sensores suportados, respeitar frequências mín/máx reais e exibir uso real de memória na Home.
* **Segundo Plano + Live Notification (`br.edu.utfpr.roadify/background_recording`):** `RecordingForegroundService` no Android (`FOREGROUND_SERVICE_LOCATION` + `PowerManager.PARTIAL_WAKE_LOCK`) e `UNUserNotificationCenter` no iOS mantêm a coleta ativa com cronômetro em tempo real e ações **"Retornar ao app"** e **"Parar coleta"**.
* **Mapas 100% OpenStreetMap:** `flutter_map` + `latlong2` nas telas de gravação, prévia ao vivo do GPS e rotas concluídas, além de tiles PNG pré-embutidos em base64 no `relatorio_ensaio.html` exportado para funcionamento 100% offline em navegador desktop via `file://`.

---

## 🌍 Internacionalização (PT / EN / ES)

O pipeline oficial do Flutter (`l10n.yaml` + `generate: true` no `pubspec.yaml`) permanece ativo, estendido pelo catálogo central em `lib/l10n/app_localizations_catalog.dart` para traduções completas em Português, Inglês e Espanhol (incluindo fichas técnicas de sensores, cruzamento de mídias, especificações e labels da notificação persistente):

```dart
import 'package:roadify_app/l10n/app_localizations_catalog.dart';

Text(AppLocalizations.of(context).text('latestCollections'));
```

---

## 📁 Estrutura de Pastas (`lib/`)

```text
lib/
├── core/
│   ├── database/         # Drift (SQLite v4): AppDatabase, DAOs, Tables, Migrations e TimestampExtensions
│   ├── device/           # DeviceHardwareService (sensores e armazenamento nativo)
│   ├── di/               # GetIt (setup_locator.dart)
│   ├── l10n/             # LocaleController (pt / en / es)
│   ├── maps/             # Camada OpenStreetMap (osm_tile_layer.dart)
│   ├── navigation/       # PillDockScaffold
│   ├── session/          # BackgroundRecordingService e SessionLifecycleOrchestrator
│   ├── theme/            # AppColors, AppDimensions, AppTypography, AppTheme, ThemeController
│   ├── utils/            # SnackbarHelper
│   └── widgets/          # AppLoadingIndicator, EmptyStateWidget
├── features/
│   ├── home/             # HomeScreen, HomeHealthViewModel e armazenamento real
│   ├── coleta/           # ColetaScreen, limites reais do hardware, permissões e orientação
│   ├── gravacao/         # GravacaoScreen, SensorSamplingIsolate, mapas OSM e mídias
│   ├── sensores/         # SensoresScreen (Nível Bolha + catálogo Sensores + SensorDetailModalSheet)
│   ├── dados/            # DadosScreen, RunCompletedRouteMap, RunDetailsLoader, RunHtmlReportGenerator, RunExportService
│   ├── veiculos/         # VehiclesManagementScreen, VehicleUiHelper, VehicleViewModel
│   └── auth_config/      # ConfigScreen (tema, idioma, veículo padrão e taxa padrão)
├── l10n/                 # .arb, arquivos gerados e app_localizations_catalog.dart
└── main.dart
```

---

## 🧪 Comandos de Validação e Build

```bash
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
flutter build apk --release
```
