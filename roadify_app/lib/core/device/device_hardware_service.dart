import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Sensores disponíveis para seleção na coleta do Roadify.
enum SensorColeta { acelerometro, giroscopio, gps, camera, audio }

/// Informações reais de armazenamento interno do dispositivo.
@immutable
class DeviceStorageInfo {
  final int totalBytes;
  final int availableBytes;
  final int usedBytes;
  final bool isFromHardware;

  const DeviceStorageInfo({
    required this.totalBytes,
    required this.availableBytes,
    required this.usedBytes,
    this.isFromHardware = false,
  });

  double get usedFraction {
    if (totalBytes <= 0) return 0.0;
    return (usedBytes / totalBytes).clamp(0.0, 1.0);
  }

  static String formatBytes(int bytes) {
    if (bytes < 0) return '0 B';
    const gb = 1024 * 1024 * 1024;
    const mb = 1024 * 1024;
    if (bytes >= gb) {
      return '${(bytes / gb).toStringAsFixed(1).replaceAll('.', ',')} GB';
    }
    return '${(bytes / mb).toStringAsFixed(1).replaceAll('.', ',')} MB';
  }

  String get formattedAvailable => formatBytes(availableBytes);
  String get formattedUsed => formatBytes(usedBytes);
  String get formattedTotal => formatBytes(totalBytes);
}

/// Especificações técnicas e operacionais de um sensor do aparelho.
@immutable
class DeviceSensorSpec {
  final SensorColeta sensor;
  final bool isAvailable;
  final bool isRequired;
  final String hardwareName;
  final String vendor;
  final int version;
  final int minFrequencyHz;
  final int maxFrequencyHz;
  final int recommendedFrequencyHz;
  final String frequencyUnit;
  final double? maxRange;
  final String rangeUnit;
  final String limitsLabel;
  final double? resolution;
  final double? powerMa;
  final int? fifoMaxEvents;
  final bool hasFrontCamera;
  final bool hasRearCamera;
  final Map<String, String> extraDetails;

  const DeviceSensorSpec({
    required this.sensor,
    required this.isAvailable,
    required this.isRequired,
    required this.hardwareName,
    required this.vendor,
    this.version = 1,
    required this.minFrequencyHz,
    required this.maxFrequencyHz,
    required this.recommendedFrequencyHz,
    this.frequencyUnit = 'Hz',
    this.maxRange,
    this.rangeUnit = '',
    required this.limitsLabel,
    this.resolution,
    this.powerMa,
    this.fifoMaxEvents,
    this.hasFrontCamera = true,
    this.hasRearCamera = true,
    this.extraDetails = const {},
  });

  int clampFrequency(int value) {
    if (maxFrequencyHz < minFrequencyHz) return minFrequencyHz;
    return value.clamp(minFrequencyHz, maxFrequencyHz);
  }

  String get modelAndVendor {
    final cleanVendor = vendor.trim();
    final cleanName = hardwareName.trim();
    if (cleanVendor.isEmpty) return cleanName;
    if (cleanName.toLowerCase().contains(cleanVendor.toLowerCase())) {
      return cleanName;
    }
    return '$cleanVendor • $cleanName';
  }

  Map<String, dynamic> toJson() => {
    'sensor': sensor.name,
    'isAvailable': isAvailable,
    'isRequired': isRequired,
    'hardwareName': hardwareName,
    'vendor': vendor,
    'version': version,
    'minFrequencyHz': minFrequencyHz,
    'maxFrequencyHz': maxFrequencyHz,
    'recommendedFrequencyHz': recommendedFrequencyHz,
    'frequencyUnit': frequencyUnit,
    'maxRange': maxRange,
    'rangeUnit': rangeUnit,
    'limitsLabel': limitsLabel,
    'resolution': resolution,
    'powerMa': powerMa,
    'fifoMaxEvents': fifoMaxEvents,
    'hasFrontCamera': hasFrontCamera,
    'hasRearCamera': hasRearCamera,
    'extraDetails': extraDetails,
  };
}

/// Catálogo completo dos sensores necessários ao aplicativo detectados no aparelho.
@immutable
class DeviceSensorsCatalog {
  final Map<SensorColeta, DeviceSensorSpec> specs;
  final bool isFromHardware;

  const DeviceSensorsCatalog({
    required this.specs,
    this.isFromHardware = false,
  });

  static const List<SensorColeta> orderedSensors = [
    SensorColeta.acelerometro,
    SensorColeta.gps,
    SensorColeta.giroscopio,
    SensorColeta.camera,
    SensorColeta.audio,
  ];

  DeviceSensorSpec specFor(SensorColeta sensor) =>
      specs[sensor] ?? DeviceSensorsCatalog.fallback().specs[sensor]!;

  List<DeviceSensorSpec> get allSpecs =>
      orderedSensors.map(specFor).toList(growable: false);

  List<DeviceSensorSpec> get availableSpecs =>
      allSpecs.where((s) => s.isAvailable).toList(growable: false);

  int get availableCount => availableSpecs.length;

  /// Catálogo padrão utilizado em testes de widget ou plataformas desktop.
  factory DeviceSensorsCatalog.fallback({
    bool isFromHardware = false,
    bool gyroscopeAvailable = true,
    bool cameraAvailable = true,
    bool audioAvailable = true,
    int accelMinHz = 50,
    int accelMaxHz = 500,
    int gyroMinHz = 50,
    int gyroMaxHz = 500,
    int gpsMinHz = 1,
    int gpsMaxHz = 10,
  }) {
    return DeviceSensorsCatalog(
      isFromHardware: isFromHardware,
      specs: {
        SensorColeta.acelerometro: _buildAccelSpec(
          isAvailable: true,
          hardwareName: 'Acelerômetro Triaxial MEMS',
          vendor: 'Dispositivo Local',
          version: 1,
          minHz: accelMinHz,
          maxHz: accelMaxHz,
          maxRange: 78.45,
          resolution: 0.0024,
          powerMa: 0.25,
          fifoMaxEvents: 3000,
        ),
        SensorColeta.gps: _buildGpsSpec(
          isAvailable: true,
          hardwareName: 'Receptor GNSS Multibanda',
          vendor: 'Dispositivo Local',
          version: 1,
          minHz: gpsMinHz,
          maxHz: gpsMaxHz,
          providerEnabled: true,
        ),
        SensorColeta.giroscopio: _buildGyroSpec(
          isAvailable: gyroscopeAvailable,
          hardwareName: gyroscopeAvailable
              ? 'Giroscópio Triaxial MEMS'
              : 'Indisponível',
          vendor: 'Dispositivo Local',
          version: 1,
          minHz: gyroMinHz,
          maxHz: gyroMaxHz,
          maxRange: 34.91,
          resolution: 0.0012,
          powerMa: 0.55,
          fifoMaxEvents: 3000,
        ),
        SensorColeta.camera: _buildCameraSpec(
          isAvailable: cameraAvailable,
          hardwareName: cameraAvailable
              ? 'Câmera Digital (Traseira e Frontal)'
              : 'Indisponível',
          vendor: 'Dispositivo Local',
          version: 2,
          minFps: 15,
          maxFps: 60,
          maxMegapixels: 12.0,
          hasFrontCamera: cameraAvailable,
          hasRearCamera: cameraAvailable,
        ),
        SensorColeta.audio: _buildAudioSpec(
          isAvailable: audioAvailable,
          hardwareName: audioAvailable
              ? 'Microfone Integrado (AAC-LC)'
              : 'Indisponível',
          vendor: 'Dispositivo Local',
          version: 1,
          minHz: 8000,
          maxHz: 48000,
          sampleRateHz: 44100,
        ),
      },
    );
  }

  static DeviceSensorSpec _buildAccelSpec({
    required bool isAvailable,
    required String hardwareName,
    required String vendor,
    required int version,
    required int minHz,
    required int maxHz,
    double? maxRange,
    double? resolution,
    double? powerMa,
    int? fifoMaxEvents,
  }) {
    final safeMin = math.max(1, minHz);
    final safeMax = math.max(safeMin, maxHz);
    // Para análise de irregularidade de pavimento (IRI / RMSVA até ~20 Hz de banda útil),
    // 200 Hz garante oversampling confortável sem saturar o SQLite/CPU (ou máximo suportado).
    final recommended = math.min(200, safeMax).clamp(safeMin, safeMax);
    final rangeLabel = maxRange != null
        ? '±${maxRange.toStringAsFixed(1)} m/s² (~${(maxRange / 9.80665).toStringAsFixed(0)} g)'
        : '±78,5 m/s² (±8 g)';
    return DeviceSensorSpec(
      sensor: SensorColeta.acelerometro,
      isAvailable: isAvailable,
      isRequired: true,
      hardwareName: hardwareName,
      vendor: vendor,
      version: version,
      minFrequencyHz: safeMin,
      maxFrequencyHz: safeMax,
      recommendedFrequencyHz: recommended,
      frequencyUnit: 'Hz',
      maxRange: maxRange,
      rangeUnit: 'm/s²',
      limitsLabel: '$rangeLabel • $safeMin–$safeMax Hz',
      resolution: resolution,
      powerMa: powerMa,
      fifoMaxEvents: fifoMaxEvents,
      extraDetails: {
        'Eixos': '3 eixos (X lateral, Y longitudinal, Z vertical)',
        'Unidade': 'm/s² (inclui gravidade ~9,81 m/s²)',
        if (resolution != null)
          'Resolução': '${resolution.toStringAsFixed(5)} m/s²',
        if (powerMa != null)
          'Consumo típico': '${powerMa.toStringAsFixed(2)} mA',
        if (fifoMaxEvents != null && fifoMaxEvents > 0)
          'Buffer hardware (FIFO)': '$fifoMaxEvents eventos',
      },
    );
  }

  static DeviceSensorSpec _buildGpsSpec({
    required bool isAvailable,
    required String hardwareName,
    required String vendor,
    required int version,
    required int minHz,
    required int maxHz,
    bool providerEnabled = true,
    int? gnssYear,
  }) {
    final safeMin = math.max(1, minHz);
    final safeMax = math.max(safeMin, maxHz);
    // 5 Hz (ou 1 Hz em chips limitados) oferece boa definição de curva e velocidade
    // mantendo compatibilidade com o agrupamento por segundo do servidor Roadify Web.
    final recommended = math.min(5, safeMax).clamp(safeMin, safeMax);
    return DeviceSensorSpec(
      sensor: SensorColeta.gps,
      isAvailable: isAvailable,
      isRequired: true,
      hardwareName: hardwareName,
      vendor: vendor,
      version: version,
      minFrequencyHz: safeMin,
      maxFrequencyHz: safeMax,
      recommendedFrequencyHz: recommended,
      frequencyUnit: 'Hz',
      rangeUnit: '° / m / km/h',
      limitsLabel: 'Lat [-90°, +90°], Lon [-180°, +180°] • $safeMin–$safeMax Hz',
      extraDetails: {
        'Constelações': 'GPS / GLONASS / Galileo / BeiDou (GNSS)',
        'Parâmetros': 'Latitude, Longitude, Altitude, Velocidade, Rumo, Precisão',
        'Provedor GPS ativo': providerEnabled ? 'Sim' : 'Desativado nas configurações',
        if (gnssYear != null && gnssYear > 0) 'Ano do hardware GNSS': '$gnssYear',
      },
    );
  }

  static DeviceSensorSpec _buildGyroSpec({
    required bool isAvailable,
    required String hardwareName,
    required String vendor,
    required int version,
    required int minHz,
    required int maxHz,
    double? maxRange,
    double? resolution,
    double? powerMa,
    int? fifoMaxEvents,
  }) {
    final safeMin = math.max(1, minHz);
    final safeMax = math.max(safeMin, maxHz);
    // 100 Hz sincroniza bem com inclinações de carroceria (pitch/roll/yaw) em pista.
    final recommended = math.min(100, safeMax).clamp(safeMin, safeMax);
    final rangeLabel = maxRange != null
        ? '±${maxRange.toStringAsFixed(1)} rad/s (~${(maxRange * 180 / math.pi).toStringAsFixed(0)} °/s)'
        : '±34,9 rad/s (±2000 °/s)';
    return DeviceSensorSpec(
      sensor: SensorColeta.giroscopio,
      isAvailable: isAvailable,
      isRequired: false,
      hardwareName: hardwareName,
      vendor: vendor,
      version: version,
      minFrequencyHz: safeMin,
      maxFrequencyHz: safeMax,
      recommendedFrequencyHz: recommended,
      frequencyUnit: 'Hz',
      maxRange: maxRange,
      rangeUnit: 'rad/s',
      limitsLabel: '$rangeLabel • $safeMin–$safeMax Hz',
      resolution: resolution,
      powerMa: powerMa,
      fifoMaxEvents: fifoMaxEvents,
      extraDetails: {
        'Eixos': '3 eixos (Roll X, Pitch Y, Yaw Z)',
        'Unidade': 'rad/s (velocidade angular)',
        if (resolution != null)
          'Resolução': '${resolution.toStringAsFixed(5)} rad/s',
        if (powerMa != null)
          'Consumo típico': '${powerMa.toStringAsFixed(2)} mA',
        if (fifoMaxEvents != null && fifoMaxEvents > 0)
          'Buffer hardware (FIFO)': '$fifoMaxEvents eventos',
      },
    );
  }

  static DeviceSensorSpec _buildCameraSpec({
    required bool isAvailable,
    required String hardwareName,
    required String vendor,
    required int version,
    required int minFps,
    required int maxFps,
    double? maxMegapixels,
    required bool hasFrontCamera,
    required bool hasRearCamera,
  }) {
    final safeMin = math.max(1, minFps);
    final safeMax = math.max(safeMin, maxFps);
    final recommended = math.min(30, safeMax).clamp(safeMin, safeMax);
    final mpLabel = maxMegapixels != null && maxMegapixels > 0
        ? '${maxMegapixels.toStringAsFixed(1)} MP • '
        : '';
    return DeviceSensorSpec(
      sensor: SensorColeta.camera,
      isAvailable: isAvailable,
      isRequired: false,
      hardwareName: hardwareName,
      vendor: vendor,
      version: version,
      minFrequencyHz: safeMin,
      maxFrequencyHz: safeMax,
      recommendedFrequencyHz: recommended,
      frequencyUnit: 'fps',
      maxRange: maxMegapixels,
      rangeUnit: 'MP',
      limitsLabel: '${mpLabel}Vídeos 1–120 s • $safeMin–$safeMax fps',
      resolution: maxMegapixels,
      hasFrontCamera: hasFrontCamera,
      hasRearCamera: hasRearCamera,
      extraDetails: {
        'Câmera traseira': hasRearCamera ? 'Disponível' : 'Indisponível',
        'Câmera frontal': hasFrontCamera ? 'Disponível' : 'Indisponível',
        'Duração máxima de vídeo': '1 a 120 s por clipe',
        'Modos': 'Fotos georreferenciadas (JPG) e vídeos (MP4)',
      },
    );
  }

  static DeviceSensorSpec _buildAudioSpec({
    required bool isAvailable,
    required String hardwareName,
    required String vendor,
    required int version,
    required int minHz,
    required int maxHz,
    required int sampleRateHz,
  }) {
    final safeMin = math.max(8000, minHz);
    final safeMax = math.max(safeMin, maxHz);
    final recommended = math.min(44100, safeMax).clamp(safeMin, safeMax);
    return DeviceSensorSpec(
      sensor: SensorColeta.audio,
      isAvailable: isAvailable,
      isRequired: false,
      hardwareName: hardwareName,
      vendor: vendor,
      version: version,
      minFrequencyHz: safeMin,
      maxFrequencyHz: safeMax,
      recommendedFrequencyHz: recommended,
      frequencyUnit: 'Hz',
      maxRange: 120.0,
      rangeUnit: 'dBFS',
      limitsLabel:
          'Faixa dinâmica -120 a 0 dBFS • ${(safeMin / 1000).toStringAsFixed(0)}–${(safeMax / 1000).toStringAsFixed(1)} kHz • 1–300 s',
      resolution: 16.0,
      extraDetails: {
        'Codec de gravação': 'AAC-LC (.m4a)',
        'Taxa nativa de saída': '$sampleRateHz Hz',
        'Duração máxima por clipe': '1 a 300 s',
        'Uso em pista': 'Notas de voz georreferenciadas de ocorrências',
      },
    );
  }
}

/// Serviço responsável por consultar hardware real (sensores e armazenamento)
/// via MethodChannel nativo, com fallback seguro para testes e desktop.
class DeviceHardwareService {
  static const MethodChannel _channel = MethodChannel(
    'br.edu.utfpr.roadify/device_hardware',
  );

  final Future<DeviceStorageInfo> Function()? storageInfoProvider;
  final Future<DeviceSensorsCatalog> Function()? sensorsCatalogProvider;

  DeviceSensorsCatalog? _cachedCatalog;

  DeviceHardwareService({
    this.storageInfoProvider,
    this.sensorsCatalogProvider,
  });

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  /// Retorna informações reais de armazenamento do aparelho.
  Future<DeviceStorageInfo> getStorageInfo() async {
    if (storageInfoProvider != null) {
      return storageInfoProvider!();
    }
    if (!_isWidgetTest) {
      try {
        final raw = await _channel
            .invokeMapMethod<String, dynamic>('getStorageInfo')
            .timeout(const Duration(seconds: 2));
        if (raw != null) {
          final total = (raw['totalBytes'] as num?)?.toInt() ?? 0;
          final available = (raw['availableBytes'] as num?)?.toInt() ?? 0;
          final used = (raw['usedBytes'] as num?)?.toInt() ??
              math.max(0, total - available);
          if (total > 0) {
            return DeviceStorageInfo(
              totalBytes: total,
              availableBytes: available,
              usedBytes: used,
              isFromHardware: true,
            );
          }
        }
      } catch (_) {}

      if (Platform.isMacOS || Platform.isLinux) {
        final desktop = await _readPosixDiskUsage();
        if (desktop != null) return desktop;
      }
    }

    const totalBytes = 128 * 1024 * 1024 * 1024;
    const availableBytes = 42 * 1024 * 1024 * 1024;
    return const DeviceStorageInfo(
      totalBytes: totalBytes,
      availableBytes: availableBytes,
      usedBytes: totalBytes - availableBytes,
      isFromHardware: false,
    );
  }

  /// Consulta e retorna o catálogo dos sensores do aparelho.
  Future<DeviceSensorsCatalog> getSensorsCatalog({
    bool forceRefresh = false,
  }) async {
    if (sensorsCatalogProvider != null) {
      final result = await sensorsCatalogProvider!();
      _cachedCatalog = result;
      return result;
    }
    if (!forceRefresh && _cachedCatalog != null) {
      return SynchronousFuture<DeviceSensorsCatalog>(_cachedCatalog!);
    }
    if (_isWidgetTest) {
      _cachedCatalog ??= DeviceSensorsCatalog.fallback();
      return SynchronousFuture<DeviceSensorsCatalog>(_cachedCatalog!);
    }
    try {
      final rawList = await _channel
          .invokeListMethod<dynamic>('getSensorsCatalog')
          .timeout(const Duration(seconds: 2));
      if (rawList != null && rawList.isNotEmpty) {
        final parsed = _parseCatalog(rawList);
        _cachedCatalog = parsed;
        return parsed;
      }
    } catch (_) {}

    final fallback = DeviceSensorsCatalog.fallback();
    _cachedCatalog = fallback;
    return fallback;
  }

  DeviceSensorsCatalog _parseCatalog(List<dynamic> rawList) {
    final fallback = DeviceSensorsCatalog.fallback();
    final map = Map<SensorColeta, DeviceSensorSpec>.from(fallback.specs);

    for (final entry in rawList) {
      if (entry is! Map) continue;
      final data = Map<String, dynamic>.from(entry);
      final id = data['sensorId']?.toString();
      final sensor = SensorColeta.values.cast<SensorColeta?>().firstWhere(
        (s) => s?.name == id,
        orElse: () => null,
      );
      if (sensor == null) continue;

      final isAvailable = data['isAvailable'] as bool? ?? false;
      final hardwareName =
          data['hardwareName']?.toString() ?? fallback.specFor(sensor).hardwareName;
      final vendor = data['vendor']?.toString() ?? 'Dispositivo';
      final version = (data['version'] as num?)?.toInt() ?? 1;
      final minHz = (data['minFrequencyHz'] as num?)?.toInt() ?? 1;
      final maxHz = (data['maxFrequencyHz'] as num?)?.toInt() ?? 100;
      final maxRange = (data['maxRange'] as num?)?.toDouble();
      final resolution = (data['resolution'] as num?)?.toDouble();
      final powerMa = (data['powerMa'] as num?)?.toDouble();
      final fifoMaxEvents = (data['fifoMaxEvents'] as num?)?.toInt();

      map[sensor] = switch (sensor) {
        SensorColeta.acelerometro => DeviceSensorsCatalog._buildAccelSpec(
          isAvailable: isAvailable,
          hardwareName: hardwareName,
          vendor: vendor,
          version: version,
          minHz: minHz,
          maxHz: maxHz,
          maxRange: maxRange,
          resolution: resolution,
          powerMa: powerMa,
          fifoMaxEvents: fifoMaxEvents,
        ),
        SensorColeta.gps => DeviceSensorsCatalog._buildGpsSpec(
          isAvailable: isAvailable,
          hardwareName: hardwareName,
          vendor: vendor,
          version: version,
          minHz: minHz,
          maxHz: maxHz,
          providerEnabled: data['providerEnabled'] as bool? ?? true,
          gnssYear: (data['gnssYear'] as num?)?.toInt(),
        ),
        SensorColeta.giroscopio => DeviceSensorsCatalog._buildGyroSpec(
          isAvailable: isAvailable,
          hardwareName: hardwareName,
          vendor: vendor,
          version: version,
          minHz: minHz,
          maxHz: maxHz,
          maxRange: maxRange,
          resolution: resolution,
          powerMa: powerMa,
          fifoMaxEvents: fifoMaxEvents,
        ),
        SensorColeta.camera => DeviceSensorsCatalog._buildCameraSpec(
          isAvailable: isAvailable,
          hardwareName: hardwareName,
          vendor: vendor,
          version: version,
          minFps: minHz,
          maxFps: maxHz,
          maxMegapixels: (data['maxMegapixels'] as num?)?.toDouble() ?? maxRange,
          hasFrontCamera: data['hasFrontCamera'] as bool? ?? true,
          hasRearCamera: data['hasRearCamera'] as bool? ?? true,
        ),
        SensorColeta.audio => DeviceSensorsCatalog._buildAudioSpec(
          isAvailable: isAvailable,
          hardwareName: hardwareName,
          vendor: vendor,
          version: version,
          minHz: minHz,
          maxHz: maxHz,
          sampleRateHz: (data['sampleRateHz'] as num?)?.toInt() ?? maxHz,
        ),
      };
    }

    return DeviceSensorsCatalog(specs: map, isFromHardware: true);
  }

  Future<DeviceStorageInfo?> _readPosixDiskUsage() async {
    try {
      final result = await Process.run('df', ['-k', Directory.current.path]);
      if (result.exitCode != 0) return null;
      final lines = result.stdout.toString().trim().split('\n');
      if (lines.length < 2) return null;
      final parts = lines.last.trim().split(RegExp(r'\s+'));
      if (parts.length < 4) return null;
      final totalKb = int.tryParse(parts[1]);
      final usedKb = int.tryParse(parts[2]);
      final availKb = int.tryParse(parts[3]);
      if (totalKb == null || availKb == null) return null;
      final totalBytes = totalKb * 1024;
      final availableBytes = availKb * 1024;
      final usedBytes = usedKb != null
          ? usedKb * 1024
          : math.max(0, totalBytes - availableBytes);
      return DeviceStorageInfo(
        totalBytes: totalBytes,
        availableBytes: availableBytes,
        usedBytes: usedBytes,
        isFromHardware: true,
      );
    } catch (_) {
      return null;
    }
  }
}
