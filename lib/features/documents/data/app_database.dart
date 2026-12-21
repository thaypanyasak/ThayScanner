import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

class Folders extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get colorHex =>
      text().withDefault(const Constant('#0A66C2'))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Documents extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get folderId => text()
      .nullable()
      .references(Folders, #id, onDelete: KeyAction.setNull)();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  TextColumn get coverThumbnailPath => text().nullable()();
  TextColumn get lastExportedPdfPath => text().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class DocumentPages extends Table {
  TextColumn get id => text()();
  TextColumn get documentId => text()
      .references(Documents, #id, onDelete: KeyAction.cascade)();
  IntColumn get orderIndex => integer()();
  TextColumn get originalImagePath => text()();
  TextColumn get preCropImagePath => text().nullable()();
  TextColumn get processedImagePath => text().nullable()();
  TextColumn get thumbnailPath => text()();
  TextColumn get filterType =>
      text().withDefault(const Constant('original'))();
  RealColumn get brightness => real().withDefault(const Constant(0.0))();
  RealColumn get contrast => real().withDefault(const Constant(1.0))();
  IntColumn get rotationQuarterTurns =>
      integer().withDefault(const Constant(0))();
  TextColumn get overlaysJson => text().nullable()();
  TextColumn get ocrText => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [Folders, Documents, DocumentPages])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(documents, documents.deletedAt);
            await m.addColumn(documentPages, documentPages.preCropImagePath);
            await m.addColumn(documentPages, documentPages.overlaysJson);
            await m.addColumn(documentPages, documentPages.ocrText);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbDir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbDir.path, 'smart_scan.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
