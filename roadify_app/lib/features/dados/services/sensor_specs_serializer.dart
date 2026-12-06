import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:roadify_app/core/database/app_database.dart';
import 'package:roadify_app/core/database/timestamp_extensions.dart';
import 'package:roadify_app/features/coleta/viewmodels/coleta_viewmodel.dart';

enum SensorSpecFormat {
  csv('csv', 'CSV (.csv)'),
  txt('txt', 'TXT (.txt)'),
  json('json', 'JSON (.json)');

  final String extension;
  final String label;
  const SensorSpecFormat(this.extension, this.label);
}

class PersistedSensorSpecEntry {
  final String sensorId;
  final String sensorName;
  final bool requiredSensor;
  final bool isAvailable;
  final String hardwareName;
  final String vendor;
  final int version;
  final String configuredSetting;
  final String limits;
  final int minFrequency;
  final int maxFrequency;
  final int recommendedFrequency;
  final String frequencyUnit;
  final double? maxRange;
  final String rangeUnit;
  final double? resolution;
  final double? powerMa;
  final int? fifoMaxEvents;
  final int samplesCollected;
  final Map<String, String> extraDetails;

  const PersistedSensorSpecEntry({
    required this.sensorId,
    required this.sensorName,
    required this.requiredSensor,
    required this.isAvailable,
    required this.hardwareName,
    required this.vendor,
    required this.version,
    required this.configuredSetting,
    required this.limits,
    required this.minFrequency,
    required this.maxFrequency,
    required this.recommendedFrequency,
    required this.frequencyUnit,
    this.maxRange,
    this.rangeUnit = '',
    this.resolution,
    this.powerMa,
    this.fifoMaxEvents,
    required this.samplesCollected,
    this.extraDetails = const {},
  });

  Map<String, dynamic> toJson() => {
    'sensorId': sensorId,
    'sensorName': sensorName,
    'required': requiredSensor,
    'isAvailable': isAvailable,
    'hardwareName': hardwareName,
    'vendor': vendor,
    'version': version,
    'configuredSetting': configuredSetting,
    'limits': limits,
    'minFrequency': minFrequency,
    'maxFrequency': maxFrequency,
    'recommendedFrequency': recommendedFrequency,
    'frequencyUnit': frequencyUnit,
    'maxRange': maxRange,
    'rangeUnit': rangeUnit,
    'resolution': resolution,
    'powerMa': powerMa,
    'fifoMaxEvents': fifoMaxEvents,
    'samplesCollected': samplesCollected,
    'extraDetails': extraDetails,
  };

  factory PersistedSensorSpecEntry.fromJson(Map<String, dynamic> json) {
    final rawExtras = json['extraDetails'];
    final extras = <String, String>{};
    if (rawExtras is Map) {
      for (final e in rawExtras.entries) {
        extras[e.key.toString()] = e.value.toString();
      }
    }
    return PersistedSensorSpecEntry(
      sensorId: json['sensorId']?.toString() ?? '',
      sensorName: json['sensorName']?.toString() ?? '',
      requiredSensor: json['required'] as bool? ?? false,
      isAvailable: json['isAvailable'] as bool? ?? true,
      hardwareName: json['hardwareName']?.toString() ?? '',
      vendor: json['vendor']?.toString() ?? '',
      version: (json['version'] as num?)?.toInt() ?? 1,
      configuredSetting: json['configuredSetting']?.toString() ?? '',
      limits: json['limits']?.toString() ?? '',
      minFrequency: (json['minFrequency'] as num?)?.toInt() ?? 0,
      maxFrequency: (json['maxFrequency'] as num?)?.toInt() ?? 0,
      recommendedFrequency: (json['recommendedFrequency'] as num?)?.toInt() ?? 0,
      frequencyUnit: json['frequencyUnit']?.toString() ?? 'Hz',
      maxRange: (json['maxRange'] as num?)?.toDouble(),
      rangeUnit: json['rangeUnit']?.toString() ?? '',
      resolution: (json['resolution'] as num?)?.toDouble(),
      powerMa: (json['powerMa'] as num?)?.toDouble(),
      fifoMaxEvents: (json['fifoMaxEvents'] as num?)?.toInt(),
      samplesCollected: (json['samplesCollected'] as num?)?.toInt() ?? 0,
      extraDetails: extras,
    );
  }
}

class SensorSpecsSnapshot {
  final int runId;
  final String title;
  final String startedAtUtc;
  final String endedAtUtc;
  final String startedAtLocal;
  final String endedAtLocal;
  final String? deviceManufacturer;
  final String? deviceModel;
  final List<PersistedSensorSpecEntry> sensors;

  const SensorSpecsSnapshot({
    required this.runId,
    required this.title,
    required this.startedAtUtc,
    required this.endedAtUtc,
    required this.startedAtLocal,
    required this.endedAtLocal,
    this.deviceManufacturer,
    this.deviceModel,
    required this.sensors,
  });

  Map<String, dynamic> toJson() => {
    'runId': runId,
    'title': title,
    'startedAtUtc': startedAtUtc,
    'endedAtUtc': endedAtUtc,
    'startedAtLocal': startedAtLocal,
    'endedAtLocal': endedAtLocal,
    'device': {
      'manufacturer': deviceManufacturer,
      'model': deviceModel,
    },
    'sensors': sensors.map((s) => s.toJson()).toList(growable: false),
  };

  factory SensorSpecsSnapshot.fromJson(Map<String, dynamic> json) {
    final device = json['device'] as Map<String, dynamic>? ?? const {};
    final list = json['sensors'] as List<dynamic>? ?? const [];
    return SensorSpecsSnapshot(
      runId: (json['runId'] as num?)?.toInt() ?? 0,
      title: json['title']?.toString() ?? '',
      startedAtUtc: json['startedAtUtc']?.toString() ?? '',
      endedAtUtc: json['endedAtUtc']?.toString() ?? '',
      startedAtLocal: json['startedAtLocal']?.toString() ?? '',
      endedAtLocal: json['endedAtLocal']?.toString() ?? '',
      deviceManufacturer: device['manufacturer']?.toString(),
      deviceModel: device['model']?.toString(),
      sensors: list
          .whereType<Map>()
          .map((e) => PersistedSensorSpecEntry.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false),
    );
  }
}

class SensorSpecsSerializer {
  const SensorSpecsSerializer._();

  static String _sensorTitle(SensorColeta sensor) => switch (sensor) {
    SensorColeta.acelerometro => 'Acelerômetro',
    SensorColeta.gps => 'GPS / GNSS',
    SensorColeta.giroscopio => 'Giroscópio',
    SensorColeta.camera => 'Câmera',
    SensorColeta.audio => 'Áudio / Microfone',
  };

  static String _configuredSummary(
    SensorColeta sensor,
    ConfiguracaoColeta config,
  ) {
    final opts = config.sensoresOpcionais;
    return switch (sensor) {
      SensorColeta.acelerometro => '${config.taxaInercialHz} Hz',
      SensorColeta.gps =>
        '${config.taxaGpsHz} Hz • filtro ${config.intervaloMetros.toStringAsFixed(0)} m',
      SensorColeta.giroscopio => '${opts.gyroscopeFrequencyHz} Hz',
      SensorColeta.camera =>
        '${opts.camera.mediaType.name} • ${opts.camera.facing.name} • '
        '${opts.camera.automatic ? "auto (${opts.camera.interval} ${opts.camera.intervalUnit.name})" : "manual"}',
      SensorColeta.audio =>
        '${opts.audio.automatic ? "auto (${opts.audio.interval} ${opts.audio.intervalUnit.name})" : "manual"} • '
        'máx ${opts.audio.durationSeconds} s',
    };
  }

  static SensorSpecsSnapshot buildSnapshot({
    required int runId,
    required String title,
    required ConfiguracaoColeta config,
    required DeviceSensorsCatalog catalog,
    required DateTime startedAt,
    required DateTime endedAt,
    required int accelSamples,
    required int gpsPoints,
    required int mediaCount,
    int? gyroSamples,
    String? manufacturer,
    String? model,
  }) {
    final entries = <PersistedSensorSpecEntry>[];
    for (final sensor in DeviceSensorsCatalog.orderedSensors) {
      if (!config.sensoresSelecionados.contains(sensor)) continue;
      final spec = catalog.specFor(sensor);
      final count = switch (sensor) {
        SensorColeta.acelerometro => accelSamples,
        SensorColeta.gps => gpsPoints,
        SensorColeta.giroscopio => gyroSamples ?? accelSamples,
        SensorColeta.camera || SensorColeta.audio => mediaCount,
      };
      entries.add(
        PersistedSensorSpecEntry(
          sensorId: sensor.name,
          sensorName: _sensorTitle(sensor),
          requiredSensor: spec.isRequired,
          isAvailable: spec.isAvailable,
          hardwareName: spec.hardwareName,
          vendor: spec.vendor,
          version: spec.version,
          configuredSetting: _configuredSummary(sensor, config),
          limits: spec.limitsLabel,
          minFrequency: spec.minFrequencyHz,
          maxFrequency: spec.maxFrequencyHz,
          recommendedFrequency: spec.recommendedFrequencyHz,
          frequencyUnit: spec.frequencyUnit,
          maxRange: spec.maxRange,
          rangeUnit: spec.rangeUnit,
          resolution: spec.resolution,
          powerMa: spec.powerMa,
          fifoMaxEvents: spec.fifoMaxEvents,
          samplesCollected: count,
          extraDetails: spec.extraDetails,
        ),
      );
    }

    return SensorSpecsSnapshot(
      runId: runId,
      title: title,
      startedAtUtc: startedAt.toUtc().toIso8601String(),
      endedAtUtc: endedAt.toUtc().toIso8601String(),
      startedAtLocal: formatPreciseLocalDateTime(startedAt),
      endedAtLocal: formatPreciseLocalDateTime(endedAt),
      deviceManufacturer: manufacturer,
      deviceModel: model,
      sensors: entries,
    );
  }

  /// Reconstrói um snapshot para coletas antigas que não possuem `sensorSpecsJson`.
  static SensorSpecsSnapshot fromRunFallback(
    Run run, {
    DeviceSensorsCatalog? catalog,
  }) {
    if (run.sensorSpecsJson != null && run.sensorSpecsJson!.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(run.sensorSpecsJson!);
        if (decoded is Map<String, dynamic>) {
          return SensorSpecsSnapshot.fromJson(decoded);
        }
      } catch (_) {}
    }

    final resolvedCatalog = catalog ?? DeviceSensorsCatalog.fallback();
    Map<String, dynamic> configMap = const {};
    if (run.configurationJson != null) {
      try {
        final decoded = jsonDecode(run.configurationJson!);
        if (decoded is Map<String, dynamic>) configMap = decoded;
      } catch (_) {}
    }

    final rawSensors = configMap['sensors'] as List<dynamic>? ??
        const ['acelerometro', 'gps'];
    final selected = <SensorColeta>{};
    for (final name in rawSensors) {
      for (final s in SensorColeta.values) {
        if (s.name == name.toString()) selected.add(s);
      }
    }
    if (selected.isEmpty) {
      selected.addAll([SensorColeta.acelerometro, SensorColeta.gps]);
    }

    final accelHz =
        (configMap['accelerometerFrequencyHz'] as num?)?.toInt() ?? 200;
    final gpsHz = (configMap['gpsFrequencyHz'] as num?)?.toInt() ?? 10;
    final distM =
        (configMap['gpsDistanceIntervalMeters'] as num?)?.toDouble() ?? 20.0;
    final gyroHz = (configMap['gyroscopeFrequencyHz'] as num?)?.toInt() ?? 100;

    final config = ConfiguracaoColeta(
      sensoresSelecionados: selected,
      taxaInercialHz: accelHz,
      taxaGpsHz: gpsHz,
      intervaloMetros: distM,
      trecho: configMap['route']?.toString() ?? (run.title ?? ''),
      identificador: configMap['identifier']?.toString() ?? 'run-${run.id}',
      sensoresOpcionais: OptionalSensorSettings(gyroscopeFrequencyHz: gyroHz),
    );

    return buildSnapshot(
      runId: run.id,
      title: run.title ?? 'Coleta #${run.id}',
      config: config,
      catalog: resolvedCatalog,
      startedAt: run.recordedAt,
      endedAt: run.endedAt ?? run.recordedAt,
      accelSamples: run.accelerometerSampleCount,
      gpsPoints: run.gpsPointCount,
      mediaCount: run.mediaCount,
      manufacturer: run.deviceManufacturer,
      model: run.deviceModel,
    );
  }

  static String toJsonString(SensorSpecsSnapshot snapshot) =>
      const JsonEncoder.withIndent('  ').convert(snapshot.toJson());

  static String toCsvString(SensorSpecsSnapshot snapshot) {
    final buffer = StringBuffer();
    buffer.writeln(
      'run_id,sensor_id,sensor_name,required,available,hardware_name,vendor,'
      'version,configured_setting,limits,min_frequency,max_frequency,'
      'recommended_frequency,frequency_unit,max_range,range_unit,resolution,'
      'power_ma,fifo_max_events,samples_collected',
    );
    for (final s in snapshot.sensors) {
      buffer.writeln(
        [
          snapshot.runId,
          _csvEscape(s.sensorId),
          _csvEscape(s.sensorName),
          s.requiredSensor,
          s.isAvailable,
          _csvEscape(s.hardwareName),
          _csvEscape(s.vendor),
          s.version,
          _csvEscape(s.configuredSetting),
          _csvEscape(s.limits),
          s.minFrequency,
          s.maxFrequency,
          s.recommendedFrequency,
          _csvEscape(s.frequencyUnit),
          s.maxRange ?? '',
          _csvEscape(s.rangeUnit),
          s.resolution ?? '',
          s.powerMa ?? '',
          s.fifoMaxEvents ?? '',
          s.samplesCollected,
        ].join(','),
      );
    }
    return buffer.toString();
  }

  static String toTxtString(SensorSpecsSnapshot snapshot) {
    final b = StringBuffer()
      ..writeln('==============================================================')
      ..writeln('ROADIFY — ESPECIFICAÇÕES TÉCNICAS DOS SENSORES DO ENSAIO')
      ..writeln('==============================================================')
      ..writeln('Ensaio ID      : #${snapshot.runId}')
      ..writeln('Título         : ${snapshot.title}')
      ..writeln('Início (Local) : ${snapshot.startedAtLocal}')
      ..writeln('Término (Local): ${snapshot.endedAtLocal}')
      ..writeln('Início (UTC)   : ${snapshot.startedAtUtc}')
      ..writeln('Término (UTC)  : ${snapshot.endedAtUtc}')
      ..writeln(
        'Dispositivo    : ${[snapshot.deviceManufacturer, snapshot.deviceModel].whereType<String>().join(' ').trim()}',
      )
      ..writeln('');

    for (final s in snapshot.sensors) {
      b
        ..writeln('--------------------------------------------------------------')
        ..writeln('${s.sensorName} (${s.sensorId})')
        ..writeln('  Obrigatório          : ${s.requiredSensor ? "Sim" : "Opcional"}')
        ..writeln('  Disponível           : ${s.isAvailable ? "Sim" : "Não"}')
        ..writeln('  Hardware / Modelo    : ${s.hardwareName}')
        ..writeln('  Fabricante / Versão  : ${s.vendor} (v${s.version})')
        ..writeln('  Configuração usada   : ${s.configuredSetting}')
        ..writeln('  Limites permitidos   : ${s.limits}')
        ..writeln('  Frequência mínima    : ${s.minFrequency} ${s.frequencyUnit}')
        ..writeln('  Frequência máxima    : ${s.maxFrequency} ${s.frequencyUnit}')
        ..writeln('  Frequência recomend. : ${s.recommendedFrequency} ${s.frequencyUnit}')
        ..writeln('  Amostras / Registros : ${s.samplesCollected}');
      if (s.resolution != null) {
        b.writeln('  Resolução            : ${s.resolution} ${s.rangeUnit}');
      }
      if (s.powerMa != null) {
        b.writeln('  Consumo (mA)         : ${s.powerMa} mA');
      }
      if (s.fifoMaxEvents != null && s.fifoMaxEvents! > 0) {
        b.writeln('  Buffer FIFO          : ${s.fifoMaxEvents} eventos');
      }
      for (final extra in s.extraDetails.entries) {
        b.writeln('  ${extra.key.padRight(21)}: ${extra.value}');
      }
      b.writeln('');
    }
    return b.toString();
  }

  static String formatAs(
    SensorSpecsSnapshot snapshot,
    SensorSpecFormat format,
  ) => switch (format) {
    SensorSpecFormat.csv => toCsvString(snapshot),
    SensorSpecFormat.txt => toTxtString(snapshot),
    SensorSpecFormat.json => toJsonString(snapshot),
  };

  static Future<void> persistRunSensorSpecFiles({
    required Directory runDir,
    required SensorSpecsSnapshot snapshot,
  }) async {
    await runDir.create(recursive: true);
    await File(p.join(runDir.path, 'sensor_specs.json')).writeAsString(
      toJsonString(snapshot),
    );
    await File(p.join(runDir.path, 'sensor_specs.csv')).writeAsString(
      toCsvString(snapshot),
    );
    await File(p.join(runDir.path, 'sensor_specs.txt')).writeAsString(
      toTxtString(snapshot),
    );
  }

  static String _csvEscape(String value) {
    if (value.contains(RegExp(r'[",\n\r]'))) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}
