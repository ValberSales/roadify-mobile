# Roadify Mobile — v1.1.0

<div align="center">

[![Release](https://img.shields.io/badge/Release-v1.1.0-134E3F?logo=github&logoColor=white)](https://github.com/ValberSales/roadify-mobile/releases/tag/v1.1.0)
[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Platforms](https://img.shields.io/badge/Platforms-Android%20%7C%20iOS-brightgreen)](#-como-executar-o-projeto)
[![Database](https://img.shields.io/badge/Local%20DB-Drift%20v4%20(SQLite)-orange)](#-arquitetura-do-projeto)
[![Maps](https://img.shields.io/badge/Maps-OpenStreetMap-7EBC6F)](#-funcionalidades-da-versão-110)
[![i18n](https://img.shields.io/badge/Idiomas-PT%20%7C%20EN%20%7C%20ES-65A30D)](#-funcionalidades-da-versão-110)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](#-licença)

**Coletor Móvel Standalone de Dados Inerciais, GPS e Mídia para Triagem de Pavimentos Asfálticos**

[Download v1.1.0](#-download-android-apk--v110) •
[Visão Geral](#-visão-geral) •
[Funcionalidades](#-funcionalidades-da-versão-110) •
[Arquitetura](#-arquitetura-do-projeto) •
[Exportação ZIP](#-especificação-do-pacote-exportado-zip) •
[Como Executar](#-como-executar-o-projeto)

</div>

---

## 📦 Download (Android APK — v1.1.0)

A versão **1.1.0** está disponível para instalação direta em dispositivos Android na aba de **Releases** do repositório:

* ⬇️ **[Baixar Roadify Mobile v1.1.0 (APK)](https://github.com/ValberSales/roadify-mobile/releases/tag/v1.1.0)** — acesse os *Assets* da release `v1.1.0` e faça o download do arquivo `roadify-mobile-v1.1.0.apk`.

---

## 📌 Visão Geral

O **Roadify Mobile** é uma aplicação móvel **100% standalone (offline-first)** desenvolvida em Flutter para monitoramento e triagem preventiva de pavimentos asfálticos. Acoplado ao suporte veicular no para-brisa ou painel, o smartphone atua como uma estação portátil de aquisição inercial, georreferenciamento via OpenStreetMap e registro multimídia, gravando todos os ensaios localmente em SQLite (Drift) com timestamps em precisão sub-segundo e exportando pacotes `.zip` completos com relatório HTML 100% offline e pasta dedicada para importação no portal web Roadify.

---

## ⚡ Funcionalidades da Versão 1.1.0

### 1. 🏠 Tela Inicial (`HomeScreen`)
* **Card "Iniciar Nova Vistoria":** exibe automaticamente o **último veículo utilizado** e permite selecionar ou cadastrar veículos rapidamente.
* **Saúde do Dispositivo em Tempo Real:** monitoramento de **Bateria** (com alerta abaixo de 20%) e **Sinal GPS** (*Forte / Médio / Fraco* com raio de incerteza em metros).
* **Armazenamento Real do Aparelho:** leitura nativa (`StatFs` no Android / atributos do sistema de arquivos no iOS) exibindo espaço utilizado/total, espaço disponível e contagem real de coletas gravadas no SQLite.
* **Últimas 3 Coletas:** acesso rápido aos detalhes completos (incluindo mapa, pins de mídia e especificações exportáveis).

### 2. 🧭 Configuração de Coleta & Hardware Real (`ColetaScreen` + `Veiculos`)
* **Descoberta Nativa de Hardware (`DeviceHardwareService`):** consulta em runtime os sensores reais presentes no smartphone (`SensorManager` / `LocationManager` / `CameraManager` / `AudioManager` no Android e `CoreMotion` / `CoreLocation` / `AVFoundation` no iOS).
* **Bloqueio de Hardware Indisponível e Limites Reais:** desabilita automaticamente sensores ausentes no aparelho (giroscópio, câmera traseira/frontal ou microfone) e bloqueia seleção ou entrada manual de frequências fora dos limites mínimo/máximo reais do hardware.
* **Etapa de Orientação e Nivelamento Pré-Gravação:** registro de orientação, postura e tara angular persistida.
* **Gestão Completa de Veículos:** cadastro, edição, exclusão, veículo padrão e validação de placa (antiga e Mercosul).

### 3. ⏱️ Gravação em Pista, Segundo Plano & Live Notification (`GravacaoScreen`)
* **Telemetria em Tempo Real + Mapa OpenStreetMap (`flutter_map`):** cronômetro, velocímetro GPS, distância percorrida, osciloscópio contínuo de 60 s, consumo de RAM/bateria e traçado ao vivo do percurso sobre OpenStreetMap.
* **Execução Persistente em Segundo Plano:** serviço nativo em primeiro plano (`RecordingForegroundService` no Android com `FOREGROUND_SERVICE_LOCATION` e `PowerManager.PARTIAL_WAKE_LOCK`; suporte a localização em segundo plano no iOS) mantém sensores e GPS ativos mesmo com a tela bloqueada ou o app minimizado.
* **Live Notification Interativa:** notificação persistente exibindo o tempo decorrido ao vivo, distância acumulada, botão **"Retornar ao app"** e botão **"Parar coleta"** (que finaliza e persiste o ensaio no banco local sem necessidade de alertas internos de wakelock na UI).
* **Isolate Dedicado & Timestamps Sub-segundo (Drift Schema v4):** gravação transacional em lotes (`SensorSamplingIsolate`) preservando `recordedAtMicros` e `recordedAtIso` para acelerômetro, giroscópio, GPS e mídias (com odômetro, altitude, velocidade e precisão associados).
* **Persistência Automática de Especificações:** ao encerrar o ensaio, salva o snapshot completo dos sensores utilizados no banco (`sensorSpecsJson`) e nos arquivos locais `sensor_specs.{json,csv,txt}`.

### 4. 🎯 Sensores & Nível Bolha (`SensoresScreen`)
* **Aba Nível Bolha:** modos **Automático**, **Circular 2D** e **Tubular em T** com tolerância $\le 0{,}5^\circ$ e calibração persistida.
* **Aba Sensores (Catálogo + Modal Expandido):** lista todos os sensores necessários ao app disponíveis no aparelho em cards organizados com faixa suportada, frequência recomendada e prévia ao vivo; ao expandir em modal (`SensorDetailModalSheet`), exibe modelo/fabricante, descrição detalhada (para que serve, o que faz, como utilizar), limites permitidos, frequências mínima/máxima/recomendada com justificativa técnica, saída nos arquivos, permissões e sinal ao vivo nas configurações padrão (osciloscópios, mini-mapa OSM do GPS, prévia da câmera e teste de decibéis do microfone).

### 5. 📁 Gravações Finalizadas, Cruzamento de Dados e Exportação (`DadosScreen`)
* **Mapa OSM da Rota Concluída + Pins de Mídia (`RunCompletedRouteMap`):** exibe o traçado completo do ensaio com pins diferenciados para fotos (com miniatura), vídeos e áudios.
* **Inspeção Cruzada (`RunMediaCrossReferenceDialog`):** ao tocar em um pin no mapa ou na faixa inferior, abre a mídia (foto, player de vídeo ou player de áudio) acompanhada de data/hora completa (`dd/MM/yyyy HH:mm:ss.SSS` + UTC), GPS, velocidade, altitude, odômetro, leituras do acelerômetro (incluindo RMS e pico na janela de $\pm 1\,\text{s}$) e giroscópio do instante.
* **Visualização e Exportação de Especificações dos Sensores:** visualização inline e exportação individual em **CSV**, **TXT** ou **JSON**.

### 6. ⚙️ Configurações & Internacionalização (`ConfigScreen` + `l10n`)
* Tema **Claro**, **Escuro** ou **Sistema**, veículo padrão e taxa padrão do acelerômetro.
* **Internacionalização completa em 3 idiomas** (Português `pt`, English `en` e Español `es`) com troca instantânea sem reiniciar o app, cobrindo todas as telas, catálogos técnicos e botões da notificação persistente.

---

## 🏗️ Arquitetura do Projeto

Arquitetura **MVVM Feature-First** com injeção de dependências via `GetIt`, banco local reativo **Drift (SQLite v4)** e integração nativa via `MethodChannel` (`device_hardware` e `background_recording`):

```text
roadify_app/lib/
├── core/
│   ├── database/                 # AppDatabase (v4), DAOs, Tables, Migrations e TimestampExtensions
│   ├── device/                   # DeviceHardwareService (catálogo de sensores + armazenamento real)
│   ├── di/                       # Registro de dependências (GetIt)
│   ├── l10n/                     # LocaleController (pt / en / es)
│   ├── maps/                     # Camada padrão OpenStreetMap + provedor offline de testes
│   ├── navigation/               # PillDockScaffold
│   ├── session/                  # BackgroundRecordingService e SessionLifecycleOrchestrator
│   ├── theme/                    # FlexColorScheme, AppColors, AppDimensions, ThemeExtensions
│   ├── utils/                    # SnackbarHelper
│   └── widgets/                  # AppLoadingIndicator, EmptyStateWidget
│
├── features/
│   ├── home/                     # HomeScreen, HomeHealthViewModel, armazenamento real e últimas 3 coletas
│   ├── coleta/                   # ColetaScreen, limites reais por hardware, permissões e orientação
│   ├── gravacao/                 # GravacaoScreen, mapas OSM, SensorSamplingIsolate e mídias
│   ├── sensores/                 # Nível Bolha + catálogo Sensores + SensorDetailModalSheet
│   ├── dados/                    # DadosScreen, mapa da rota finalizada, HTML offline e RunExportService
│   ├── veiculos/                 # CRUD de veículos, seleção e validações
│   └── auth_config/              # Configurações gerais (tema, idioma, veículo e taxa padrão)
│
├── l10n/                         # Arquivos .arb, flutter gen-l10n e AppLocalizationsCatalog
└── main.dart
```

---

## 📄 Especificação do Pacote Exportado (ZIP)

Cada coleta exportada gera um arquivo `coleta_<id>_<AAAAMMDD_HHMMSS>.zip` organizado para análise humana, leitura offline no computador e upload no portal web Roadify:

```text
coleta_12_20261206_143201/
├── relatorio_ensaio.html              # Relatório interativo 100% offline (abre direto no navegador)
├── LEIA_ME.txt                        # Guia rápido da estrutura do pacote
├── importacao_plataforma_web/         # Arquivos oficiais para upload no portal web Roadify
│   ├── acc.txt                        # x;y;z;date (separador ';', decimal '.', data '%d-%m-%Y %H:%M:%S:%f')
│   ├── gps.txt                        # lat;lon;kmh;date (separador ';', decimal '.', data '%d-%m-%Y %H:%M:%S:%f')
│   ├── gyro.txt                       # x;y;z;date (quando gravado; separador ';')
│   └── config.txt                     # Manufacture;Model;Position;Vehicle;Mileage;Txgpsi;Txaccel
├── especificacoes_sensores/           # Especificações técnicas completas dos sensores usados
│   ├── sensor_specs.json
│   ├── sensor_specs.csv
│   └── sensor_specs.txt
├── dados_completos/                   # Dados brutos detalhados com datetime local + UTC sub-segundo
│   ├── run.json
│   ├── sensor_readings.csv
│   ├── accelerometer.csv
│   ├── gyroscope.csv
│   ├── gps_points.csv
│   └── media.csv
├── mapa_tiles/                        # Tiles PNG do mapa embutidos para uso sem internet
└── midias/                            # Arquivos originais organizados por tipo
    ├── fotos/
    ├── videos/
    └── audios/
```

> **Sobre o formato da plataforma web:** o backend do portal web Roadify exige arquivos `.txt` (`acc.txt`, `gps.txt`, `config.txt`) com delimitador `;`, ponto decimal `.` e timestamp UTC `%d-%m-%Y %H:%M:%S:%f` para o upload. Os equivalentes em `.csv` padrão ficam separados em `dados_completos/` e `especificacoes_sensores/`.

---

## 👥 Equipe

| Integrante | Papel | Principais Contribuições |
| :--- | :--- | :--- |
| **Valber** | Tech Lead & Integrador | Arquitetura MVVM, Design System, `PillDockScaffold`, Drift, `HomeScreen`, serviços nativos e integração final v1.1.0. |
| **Lucas** | Desenvolvedor Fullstack | Fluxo de `Coleta`, `GravacaoScreen`, `SensorSamplingIsolate`, captura multimídia e performance. |
| **Allan** | Desenvolvedor Fullstack | `SensoresScreen`, Nível Bolha Digital (Circular 2D e Tubular T), tara angular e osciloscópios ao vivo. |
| **Humberto** | Desenvolvedor Fullstack | `DadosScreen`, gestão de gravações locais, modal de detalhes e `RunExportService` (CSV/JSON/ZIP). |
| **Tiago** | Desenvolvedor Fullstack | `ConfigScreen`, gestão de preferências/temas e internacionalização (PT / EN / ES). |

---

## 🚀 Como Executar o Projeto

### Pré-requisitos
* **Flutter SDK:** canal `stable` (com Dart 3.12+)
* **Dispositivo ou Emulador:** Android ou iOS

### Passo a Passo

1. **Clonar o Repositório:**
   ```bash
   git clone https://github.com/ValberSales/roadify-mobile.git
   cd roadify-mobile/roadify_app
   ```

2. **Instalar Dependências e Gerar Localizações:**
   ```bash
   flutter pub get
   flutter gen-l10n
   ```

3. **Gerar Arquivos do Drift (caso altere tabelas/DAOs):**
   ```bash
   dart run build_runner build --delete-conflicting-outputs
   ```

4. **Executar e Validar:**
   ```bash
   flutter analyze
   flutter test
   flutter run
   ```

5. **Gerar APK Android de Release:**
   ```bash
   flutter build apk --release
   ```

---

## 📚 Documentação Complementar

* 🎨 **[Guia Técnico do App & Design System](./roadify_app/README.md)**

---

## 📜 Licença

Desenvolvido no âmbito da disciplina de Projeto de Oficina de Engenharia / Computação (UTFPR). Distribuído sob a licença MIT.
