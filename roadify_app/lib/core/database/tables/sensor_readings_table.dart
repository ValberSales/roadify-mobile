import 'package:drift/drift.dart';
import 'runs_table.dart';

@DataClassName('SensorReading')
class SensorReadingsTable extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get runId =>
      integer().references(RunsTable, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get recordedAt => dateTime()();
  IntColumn get recordedAtMicros => integer().nullable()();
  TextColumn get recordedAtIso => text().nullable()();
  RealColumn get accelerometerX => real()();
  RealColumn get accelerometerY => real()();
  RealColumn get accelerometerZ => real()();
  RealColumn get gyroscopeX => real().nullable()();
  RealColumn get gyroscopeY => real().nullable()();
  RealColumn get gyroscopeZ => real().nullable()();
  IntColumn get gyroscopeRecordedAtMicros => integer().nullable()();
  TextColumn get gyroscopeRecordedAtIso => text().nullable()();
}
