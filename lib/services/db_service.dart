import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/scanned_doc.dart';

/// Singleton SQLite helper for managing locally scanned and processed PDF records.
class DbService {
  DbService._();

  static final DbService instance = DbService._();

  static const _dbName = 'onlypdfscanner.db';
  static const _tableName = 'documents';

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, _dbName);

    return openDatabase(
      fullPath,
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_tableName (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            file_path TEXT NOT NULL,
            thumbnail_path TEXT NOT NULL,
            page_count INTEGER NOT NULL,
            file_size_bytes INTEGER NOT NULL,
            created_at INTEGER NOT NULL,
            is_locked INTEGER NOT NULL DEFAULT 0
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            'ALTER TABLE $_tableName ADD COLUMN is_locked INTEGER NOT NULL DEFAULT 0',
          );
        }
      },
    );
  }

  Future<int> insertDocument(ScannedDoc doc) async {
    final db = await database;
    return db.insert(
      _tableName,
      doc.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Fetches saved documents ordered newest first, optionally filtered by title.
  Future<List<ScannedDoc>> fetchDocuments({String query = ''}) async {
    final db = await database;
    final trimmed = query.trim();

    final rows = trimmed.isEmpty
        ? await db.query(
            _tableName,
            orderBy: 'created_at DESC, id DESC',
          )
        : await db.query(
            _tableName,
            where: 'LOWER(title) LIKE ?',
            whereArgs: ['%${trimmed.toLowerCase()}%'],
            orderBy: 'created_at DESC, id DESC',
          );

    return rows.map(ScannedDoc.fromMap).toList();
  }

  Future<int> renameDocument(int id, String newTitle) async {
    final db = await database;
    return db.update(
      _tableName,
      {'title': newTitle},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteDocument(int id) async {
    final db = await database;
    return db.delete(
      _tableName,
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
