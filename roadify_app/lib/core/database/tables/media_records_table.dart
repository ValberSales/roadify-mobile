import 'package:drift/drift.dart';
import 'runs_table.dart';

@DataClassName('MediaRecord')
class MediaRecordsTable extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get runId =>
      integer().references(RunsTable, #id, onDelete: KeyAction.cascade)();
  TextColumn get mediaType => text()();
  TextColumn get filePath => text()();
  DateTimeColumn get recordedAt => dateTime()();
  IntColumn get recordedAtMicros => integer().nullable()();
  TextColumn get recordedAtIso => text().nullable()();
  RealColumn get latitude => real().nullable()();
  RealColumn get longitude => real().nullable()();
  RealColumn get odometerKm => real().nullable()();
  RealColumn get altitudeMeters => real().nullable()();
  RealColumn get speedMetersPerSecond => real().nullable()();
  RealColumn get accuracyMeters => real().nullable()();
}
