import 'package:drift/drift.dart';
import '../app_database.dart';

/// Helpers utilitários para estratégias de migração de esquema no Drift SQLite.
class DatabaseMigrationHelper {
  final AppDatabase db;

  const DatabaseMigrationHelper(this.db);

  /// Executa operações de criação inicial de todas as tabelas e índices.
  Future<void> onCreate(Migrator m) async {
    await m.createAll();
  }

  /// Gerencia migrações incrementais de esquema versão a versão.
  Future<void> onUpgrade(Migrator m, int from, int to) async {
    // Desativa foreign keys temporariamente durante operações DDL complexas
    await db.customStatement('PRAGMA foreign_keys = OFF;');

    for (var version = from + 1; version <= to; version++) {
      await _executeMigrationStep(m, version);
    }

    // Reativa foreign keys após a conclusão das migrações
    await db.customStatement('PRAGMA foreign_keys = ON;');
  }

  /// Passos individuais de migração conforme o schemaVersion evolui
  Future<void> _executeMigrationStep(Migrator m, int targetVersion) async {
    switch (targetVersion) {
      case 2:
        await m.addColumn(db.runsTable, db.runsTable.endedAt);
        await m.addColumn(db.runsTable, db.runsTable.durationSeconds);
        await m.addColumn(db.runsTable, db.runsTable.configurationJson);
        await m.addColumn(db.runsTable, db.runsTable.deviceManufacturer);
        await m.addColumn(db.runsTable, db.runsTable.deviceModel);
        await m.addColumn(db.runsTable, db.runsTable.initialBatteryPercent);
        await m.addColumn(
          db.runsTable,
          db.runsTable.initialBatteryTemperatureC,
        );
        await m.addColumn(db.runsTable, db.runsTable.accelerometerSampleCount);
        await m.addColumn(db.runsTable, db.runsTable.gpsPointCount);
        await m.addColumn(db.runsTable, db.runsTable.mediaCount);
        await m.createTable(db.sensorReadingsTable);
        await m.createTable(db.gpsPointsTable);
        await m.createTable(db.mediaRecordsTable);
        break;
      case 3:
        await m.addColumn(db.vehicles, db.vehicles.isDefault);
        await db.customStatement('''
          UPDATE vehicles
          SET is_default = 1
          WHERE id = (
            SELECT id FROM vehicles
            WHERE is_active = 1
            ORDER BY created_at, id
            LIMIT 1
          )
        ''');
        break;
      case 4:
        // Schema v4: especificações dos sensores + timestamps sub-segundo e metadados em mídias.
        await m.addColumn(db.runsTable, db.runsTable.sensorSpecsJson);
        await m.addColumn(
          db.sensorReadingsTable,
          db.sensorReadingsTable.recordedAtMicros,
        );
        await m.addColumn(
          db.sensorReadingsTable,
          db.sensorReadingsTable.recordedAtIso,
        );
        await m.addColumn(
          db.sensorReadingsTable,
          db.sensorReadingsTable.gyroscopeRecordedAtMicros,
        );
        await m.addColumn(
          db.sensorReadingsTable,
          db.sensorReadingsTable.gyroscopeRecordedAtIso,
        );
        await m.addColumn(
          db.gpsPointsTable,
          db.gpsPointsTable.recordedAtMicros,
        );
        await m.addColumn(
          db.gpsPointsTable,
          db.gpsPointsTable.recordedAtIso,
        );
        await m.addColumn(
          db.mediaRecordsTable,
          db.mediaRecordsTable.recordedAtMicros,
        );
        await m.addColumn(
          db.mediaRecordsTable,
          db.mediaRecordsTable.recordedAtIso,
        );
        await m.addColumn(
          db.mediaRecordsTable,
          db.mediaRecordsTable.odometerKm,
        );
        await m.addColumn(
          db.mediaRecordsTable,
          db.mediaRecordsTable.altitudeMeters,
        );
        await m.addColumn(
          db.mediaRecordsTable,
          db.mediaRecordsTable.speedMetersPerSecond,
        );
        await m.addColumn(
          db.mediaRecordsTable,
          db.mediaRecordsTable.accuracyMeters,
        );
        break;
      default:
        break;
    }
  }

  /// Configuração de PRAGMAs antes da abertura de conexões.
  Future<void> beforeOpen(OpeningDetails details) async {
    // Habilita as chaves estrangeiras (Foreign Keys) para integridade relacional
    await db.customStatement('PRAGMA foreign_keys = ON;');

    // Habilita Write-Ahead Logging (WAL)
    // Essencial para aplicações de alta frequência de escrita (200 Hz),
    // evitando travamentos de banco "locked" durante os ensaios.
    await db.customStatement('PRAGMA journal_mode = WAL;');
  }
}
