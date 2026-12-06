import 'package:flutter/material.dart';
import 'package:roadify_app/core/device/device_hardware_service.dart';
import 'package:roadify_app/l10n/app_localizations_catalog.dart';

class SensorCatalogInfo {
  final String title;
  final String shortSubtitle;
  final String purpose;
  final String functionDescription;
  final String usageGuide;
  final String recommendedRationale;
  final IconData icon;
  final Color accentColor;
  final List<String> permissions;
  final String outputFormat;

  const SensorCatalogInfo({
    required this.title,
    required this.shortSubtitle,
    required this.purpose,
    required this.functionDescription,
    required this.usageGuide,
    required this.recommendedRationale,
    required this.icon,
    required this.accentColor,
    required this.permissions,
    required this.outputFormat,
  });

  static SensorCatalogInfo resolve(
    BuildContext context,
    DeviceSensorSpec spec,
  ) {
    final l10n = AppLocalizations.of(context);
    return switch (spec.sensor) {
      SensorColeta.acelerometro => SensorCatalogInfo(
        title: l10n.text('accelerometer'),
        shortSubtitle: l10n.text('roadIrregularity'),
        purpose:
            'Mede as acelerações dinâmicas e vibrações verticais da via transmitidas pela suspensão do veículo, servindo como base principal para cálculo de irregularidade (RMSVA / IRI estimado).',
        functionDescription:
            'Sensor triaxial MEMS que registra a aceleração linear nos eixos X (lateral), Y (longitudinal) e Z (vertical), incluindo a componente gravitacional (~9,81 m/s²).',
        usageGuide:
            'Fixe o smartphone firmemente em suporte rígido no painel ou para-brisa, nivele com o Nível Bolha e mantenha velocidade constante durante o trecho avaliado.',
        recommendedRationale:
            '${spec.recommendedFrequencyHz} Hz garante amostragem adequada da banda de vibração veículo-pavimento (0,5–20 Hz, superando Nyquist com folga) sem gerar ruído excessivo de motor nem sobrecarregar o banco local.',
        icon: Icons.speed_rounded,
        accentColor: const Color(0xFF3B82F6),
        permissions: const ['Sensores de movimento (alta taxa de amostragem)'],
        outputFormat: 'acc.txt (;) / sensor_readings.csv',
      ),
      SensorColeta.gps => SensorCatalogInfo(
        title: l10n.text('gps'),
        shortSubtitle: l10n.text('gpsRoads'),
        purpose:
            'Georreferencia todo o ensaio, registra velocidade instantânea, distância percorrida e permite cruzar defeitos, fotos, vídeos e áudios no mapa da via.',
        functionDescription:
            'Receptor GNSS multibanda que calcula latitude, longitude, altitude, velocidade (m/s e km/h), rumo e raio de precisão horizontal em metros.',
        usageGuide:
            'Mantenha o GPS ativado com visibilidade livre para o céu e aguarde o indicador de sinal ficar "Forte" (≤ 10 m) antes de iniciar a coleta.',
        recommendedRationale:
            '${spec.recommendedFrequencyHz} Hz acompanha curvas e variações de velocidade com fluidez mantendo sincronia direta com o agrupamento por segundo da plataforma web Roadify.',
        icon: Icons.satellite_alt_rounded,
        accentColor: const Color(0xFF0EA5E9),
        permissions: const ['Localização precisa (ACCESS_FINE_LOCATION)'],
        outputFormat: 'gps.txt (;) / gps_points.csv',
      ),
      SensorColeta.giroscopio => SensorCatalogInfo(
        title: l10n.text('gyroscope'),
        shortSubtitle: l10n.text('gyroscopeSubtitle'),
        purpose:
            'Complementa o acelerômetro registrando rolagens, arfagens e guinadas (Roll, Pitch, Yaw) da carroceria e compensando inclinações em curvas, aclives e lombadas.',
        functionDescription:
            'Sensor triaxial que mede a velocidade angular em radianos por segundo (rad/s) em torno dos três eixos espaciais do smartphone.',
        usageGuide:
            'Habilite na tela Coleta como sensor complementar quando desejar análise detalhada de atitude veicular e fusão inercial.',
        recommendedRationale:
            '${spec.recommendedFrequencyHz} Hz acompanha manobras e oscilações de carroceria com excelente precisão temporal e baixo consumo energético.',
        icon: Icons.screen_rotation_alt_rounded,
        accentColor: const Color(0xFF8B5CF6),
        permissions: const ['Sensores de movimento (sem permissão adicional)'],
        outputFormat: 'gyroscope.csv / sensor_readings.csv',
      ),
      SensorColeta.camera => SensorCatalogInfo(
        title: l10n.text('camera'),
        shortSubtitle: l10n.text('cameraSubtitle'),
        purpose:
            'Registra evidências visuais (fotos e vídeos) de buracos, trincas, remendos, sinalização ou ocorrências da pista vinculadas ao ponto GPS exato.',
        functionDescription:
            'Câmera traseira ou frontal do dispositivo com disparo manual pelo dock de gravação ou agendamento automático por tempo ou distância percorrida.',
        usageGuide:
            'Aponte a câmera escolhida para a faixa de rolamento ou acostamento sem obstruções no para-brisa. Vídeos têm limite seguro de 1 a 120 s.',
        recommendedRationale:
            'Captura discreta sob demanda ou a ${spec.recommendedFrequencyHz} fps em vídeos curtos (15–30 s) preserva armazenamento interno e evita superaquecimento.',
        icon: Icons.photo_camera_outlined,
        accentColor: const Color(0xFF10B981),
        permissions: const ['Câmera (CAMERA)'],
        outputFormat: 'JPG / MP4 georreferenciados + media.csv',
      ),
      SensorColeta.audio => SensorCatalogInfo(
        title: l10n.text('audio'),
        shortSubtitle: l10n.text('audioSubtitle'),
        purpose:
            'Permite gravar observações faladas em campo (condições climáticas, tipo de revestimento, anomalias) sem tirar a atenção da condução.',
        functionDescription:
            'Microfone integrado gravando áudio comprimido em AAC-LC (.m4a) com monitoramento de amplitude em decibéis (dBFS) e timestamp georreferenciado.',
        usageGuide:
            'Acione manualmente durante o percurso ou configure gravações automáticas periódicas com duração entre 1 e 300 s.',
        recommendedRationale:
            '${(spec.recommendedFrequencyHz / 1000).toStringAsFixed(1)} kHz em AAC-LC entrega voz perfeitamente inteligível ocupando poucos kilobytes por clipe.',
        icon: Icons.mic_none_rounded,
        accentColor: const Color(0xFFF59E0B),
        permissions: const ['Microfone (RECORD_AUDIO)'],
        outputFormat: 'M4A georreferenciado + media.csv',
      ),
    };
  }
}
