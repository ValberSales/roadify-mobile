import 'app_database.dart';

/// Drift armazena `DateTimeColumn` padrão em segundos inteiros no SQLite;
/// priorizamos `*Micros` e `*Iso` (adicionados no schema v4) para preservar sub-segundos.
DateTime _resolvePreciseUtc(
  DateTime fallback,
  int? recordedAtMicros,
  String? recordedAtIso,
) {
  if (recordedAtMicros != null) {
    return DateTime.fromMicrosecondsSinceEpoch(recordedAtMicros, isUtc: true);
  }
  if (recordedAtIso != null && recordedAtIso.isNotEmpty) {
    final parsed = DateTime.tryParse(recordedAtIso);
    if (parsed != null) return parsed.toUtc();
  }
  return fallback.toUtc();
}

/// Formata um [DateTime] com precisão de data, hora, minutos, segundos e milissegundos.
String formatPreciseLocalDateTime(DateTime dt, {bool includeMillis = true}) {
  final local = dt.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  String three(int v) => v.toString().padLeft(3, '0');
  final date = '${two(local.day)}/${two(local.month)}/${local.year}';
  final time =
      '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  if (!includeMillis) return '$date $time';
  return '$date $time.${three(local.millisecond)}';
}

/// Formata apenas o horário local (HH:mm:ss.SSS).
String formatPreciseLocalTime(DateTime dt, {bool includeMillis = true}) {
  final local = dt.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  String three(int v) => v.toString().padLeft(3, '0');
  final time =
      '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  return includeMillis ? '$time.${three(local.millisecond)}' : time;
}

extension SensorReadingTimestampExtension on SensorReading {
  DateTime get preciseRecordedAtUtc =>
      _resolvePreciseUtc(recordedAt, recordedAtMicros, recordedAtIso);

  DateTime get preciseRecordedAtLocal => preciseRecordedAtUtc.toLocal();

  DateTime? get preciseGyroRecordedAtUtc {
    if (gyroscopeX == null && gyroscopeY == null && gyroscopeZ == null) {
      return null;
    }
    return _resolvePreciseUtc(
      preciseRecordedAtUtc,
      gyroscopeRecordedAtMicros,
      gyroscopeRecordedAtIso,
    );
  }
}

extension GpsPointTimestampExtension on GpsPoint {
  DateTime get preciseRecordedAtUtc =>
      _resolvePreciseUtc(recordedAt, recordedAtMicros, recordedAtIso);

  DateTime get preciseRecordedAtLocal => preciseRecordedAtUtc.toLocal();
}

extension MediaRecordTimestampExtension on MediaRecord {
  DateTime get preciseRecordedAtUtc =>
      _resolvePreciseUtc(recordedAt, recordedAtMicros, recordedAtIso);

  DateTime get preciseRecordedAtLocal => preciseRecordedAtUtc.toLocal();
}
